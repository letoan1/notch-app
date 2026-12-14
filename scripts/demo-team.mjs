// Máy thử TeamLink bằng Node 22+: cùng giao thức và mật mã với Roost (Ed25519, X25519, HKDF, ChaChaPoly).
// Khoá và team của từng máy thử lưu ở ~/.roost-team-demo/<tên>.json. Xem scripts/demo-team.sh.
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const [cmd, who, ...rest] = process.argv.slice(2);
const dir = path.join(os.homedir(), ".roost-team-demo");
const file = path.join(dir, `${who}.json`);
const usage = () => { console.log(`dùng:
  demo-team.sh create <máy> <team>          tạo team (máy này là admin), rồi nghe
  demo-team.sh invite <máy>                 admin tạo mã mời (máy đang nghe thì gõ /invite)
  demo-team.sh join <máy> <mã mời>          xin vào team, chờ duyệt, rồi nghe
  demo-team.sh listen <máy> [--approve]     nghe tin, gõ một dòng để gửi; "@<mã máy> chữ" gửi riêng,
                                            "/file <đường dẫn>", "/knock <mã máy> chữ", "/invite"
  demo-team.sh send <máy> <chữ> [mã máy]    gửi cả team hoặc gửi riêng
  demo-team.sh who <máy>                    mã máy, vân tay, thành viên
TEAM_URL mặc định ws://localhost:8787`); process.exit(1); };
if (!cmd || !who || !/^[a-z0-9-]+$/.test(who)) usage();

// MARK: Khoá và cấu hình

const b64 = (b) => Buffer.from(b).toString("base64");
const unb64 = (s) => Buffer.from(s, "base64");
const b64url = (s) => s.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const fromUrl = (s) => Buffer.from(s.replace(/-/g, "+").replace(/_/g, "/"), "base64");

function load() {
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, "utf8"));
  const s = crypto.generateKeyPairSync("ed25519"), a = crypto.generateKeyPairSync("x25519");
  const cfg = { sign: s.privateKey.export({ format: "jwk" }), agree: a.privateKey.export({ format: "jwk" }) };
  fs.writeFileSync(file, JSON.stringify(cfg), { mode: 0o600 });
  return cfg;
}
const cfg = load();
const displayName = process.env.DEMO_NAME || who;   // tên hiện trên notch, mặc định là tên máy thử
const save = () => fs.writeFileSync(file, JSON.stringify(cfg), { mode: 0o600 });
const signPriv = crypto.createPrivateKey({ key: cfg.sign, format: "jwk" });
const agreePriv = crypto.createPrivateKey({ key: cfg.agree, format: "jwk" });
const signPub = b64(fromUrl(cfg.sign.x));
const agreePub = b64(fromUrl(cfg.agree.x));
const deviceID = (signB64) => crypto.createHash("sha256").update(unb64(signB64)).digest("hex").slice(0, 16);
const device = deviceID(signPub);
const fingerprint = (d) => `${d.slice(0, 4)} ${d.slice(4, 8)}`.toUpperCase();
const sign = (text) => b64(crypto.sign(null, Buffer.from(text), signPriv));
const verify = (pubB64, text, sig) => {
  try {
    const key = crypto.createPublicKey({ key: { kty: "OKP", crv: "Ed25519", x: b64url(pubB64) }, format: "jwk" });
    return crypto.verify(null, Buffer.from(text), key, unb64(sig));
  } catch { return false; }
};

// Chuỗi được ký: giống server/team-link/src/protocol.ts và Sources/Notch/TeamCrypto.swift.
const helloText = (team, nonce) => ["roost-hello-v1", team, nonce].join("\n");
const memberText = (team, m) => ["roost-member-v1", team, m.device, m.name, m.sign, m.agree, m.by, String(m.ts)].join("\n");
const envelopeText = (team, e) => ["roost-msg-v1", team, e.id, e.from, String(e.ts), e.box,
  Object.keys(e.keys).sort().map((d) => `${d}:${e.keys[d]}`).join(",")].join("\n");

function record(team, m) {
  const r = { ...m, by: device, ts: Date.now() };
  return { ...r, sig: sign(memberText(team, r)) };
}

function verifiedMembers(list) {
  const root = list.find((m) => m.device === cfg.root);
  if (!root || root.by !== cfg.root || deviceID(root.sign) !== cfg.root || !verify(root.sign, memberText(cfg.team, root), root.sig)) return [];
  return list.filter((m) => m.by === cfg.root && deviceID(m.sign) === m.device
    && (m.device === cfg.root || verify(root.sign, memberText(cfg.team, m), m.sig)));
}

// MARK: Mã hoá (ChaChaPoly combined = nonce 12 + bản mã + tag 16, giống CryptoKit)

function seal(key, plain, aad) {
  const nonce = crypto.randomBytes(12);
  const c = crypto.createCipheriv("chacha20-poly1305", key, nonce, { authTagLength: 16 });
  if (aad) c.setAAD(aad, { plaintextLength: plain.length });
  return Buffer.concat([nonce, c.update(plain), c.final(), c.getAuthTag()]);
}
function open(key, combined, aad) {
  const nonce = combined.subarray(0, 12), tag = combined.subarray(combined.length - 16), ct = combined.subarray(12, combined.length - 16);
  const d = crypto.createDecipheriv("chacha20-poly1305", key, nonce, { authTagLength: 16 });
  if (aad) d.setAAD(aad, { plaintextLength: ct.length });
  d.setAuthTag(tag);
  return Buffer.concat([d.update(ct), d.final()]);
}
function wrapKey(peerAgreeB64, id, from, to) {
  const pub = crypto.createPublicKey({ key: { kty: "OKP", crv: "X25519", x: b64url(peerAgreeB64) }, format: "jwk" });
  const shared = crypto.diffieHellman({ privateKey: agreePriv, publicKey: pub });
  return Buffer.from(crypto.hkdfSync("sha256", shared, Buffer.from(id), Buffer.from(["roost-wrap-v1", cfg.team, from, to].join("\n")), 32));
}
const bodyAAD = (id, from) => Buffer.from(["roost-body-v1", cfg.team, id, from].join("\n"));

function envelope(body, recipients) {
  const id = crypto.randomBytes(6).toString("hex");
  const msgKey = crypto.randomBytes(32);
  const box = b64(seal(msgKey, Buffer.from(JSON.stringify(body)), bodyAAD(id, device)));
  const keys = Object.fromEntries(recipients.map((r) => [r.device, b64(seal(wrapKey(r.agree, id, device, r.device), msgKey))]));
  const e = { id, from: device, ts: Date.now(), box, keys };
  return { ...e, sig: sign(envelopeText(cfg.team, e)) };
}
function openEnvelope(env, sender) {
  if (!verify(sender.sign, envelopeText(cfg.team, env), env.sig)) throw new Error("chữ ký sai");
  const msgKey = open(wrapKey(sender.agree, env.id, env.from, device), unb64(env.keys[device]));
  return JSON.parse(open(msgKey, unb64(env.box), bodyAAD(env.id, env.from)).toString());
}

// MARK: Kết nối

let members = [];
const log = (...a) => (cmd === "invite" ? console.error : console.log)(...a);
const nameOf = (d) => members.find((m) => m.device === d)?.name ?? d.slice(0, 6);

function run({ hello = {}, onWelcome, approve = false } = {}) {
  const ws = new WebSocket(`${cfg.server}/team/${cfg.team}`);
  const send = (f) => ws.send(JSON.stringify({ v: 1, ...f }));
  ws.onmessage = (e) => {
    if (e.data === "pong") return;
    const f = JSON.parse(e.data);
    switch (f.type) {
      case "challenge":
        return send({ type: "hello", device, sign: signPub, sig: sign(helloText(cfg.team, f.nonce)), ...hello });
      case "pending": return console.log(`chờ admin duyệt, vân tay ${fingerprint(device)}`);
      case "welcome":
        delete cfg.invite; delete cfg.joining; save();
        return onWelcome?.(send, ws);
      case "members":
        members = verifiedMembers(f.members);
        return log("thành viên:", members.map((m) => `${m.name} (${m.device})`).join(", "));
      case "presence": return log("online:", f.online.map(nameOf).join(", "));
      case "join.request":
        console.log(`${f.name} xin vào, vân tay ${fingerprint(f.device)}`);
        if (approve && deviceID(f.sign) === f.device) {
          send({ type: "member.add", member: record(cfg.team, { device: f.device, name: f.name, sign: f.sign, agree: f.agree }) });
          console.log("→ đã duyệt");
        }
        return;
      case "msg": {
        send({ type: "ack", id: f.env.id });
        const sender = members.find((m) => m.device === f.env.from);
        try {
          const body = openEnvelope(f.env, sender);
          if (body.file) return void saveFile(body.file, sender);
          console.log(`[${sender?.name ?? "?"}]${body.knock ? " 👋 gõ cửa:" : ""} ${body.text}`);
        } catch (err) { console.log(`[${f.env.from}] không mở được: ${err.message}`); }
        return;
      }
      case "upload.ticket": return onTicket?.(f);
      case "sent":
        console.log("đã tới:", f.delivered.map(nameOf).join(", ") || "-", (f.queued ?? []).length ? `| chờ offline: ${f.queued.map(nameOf).join(", ")}` : "");
        if (cmd === "send") ws.close();
        return;
      case "invite.ok": return onInvite?.(f);
      case "removed": return console.log("đã gỡ:", nameOf(f.removal.device));
      case "error": return console.error("lỗi:", f.code);
    }
  };
  if (cmd !== "send" && cmd !== "invite") {
    let buf = "";
    process.stdin.setEncoding("utf8");
    process.stdin.on("data", (d) => {
      buf += d;
      let i;
      while ((i = buf.indexOf("\n")) >= 0) {
        const line = buf.slice(0, i).trim(); buf = buf.slice(i + 1);
        if (!line) continue;
        if (line === "/invite") { inviteFrom(send); continue; }
        if (line.startsWith("/file ")) { sendFile(send, line.slice(6).trim()); continue; }
        const k = line.match(/^\/knock\s+([0-9a-f]{16})\s*(.*)$/);
        if (k) {
          const to = members.filter((x) => x.device === k[1]);
          if (to.length) send({ type: "msg", env: envelope({ text: k[2] || "Rảnh không?", knock: true, direct: true }, to) });
          continue;
        }
        const m = line.match(/^@([0-9a-f]{16})\s+(.+)$/);
        const recipients = members.filter((x) => x.device !== device && (!m || x.device === m[1]));
        if (!recipients.length) { console.log("không có người nhận"); continue; }
        send({ type: "msg", env: envelope({ text: m ? m[2] : line, direct: Boolean(m) }, recipients) });
      }
    });
  }
  ws.onclose = (e) => { if (cmd !== "send" && cmd !== "invite") console.log("đóng", e.code); process.exit(0); };
  ws.onerror = () => { console.error("không nối được", cfg.server); process.exit(1); };
  setInterval(() => ws.readyState === 1 && ws.send("ping"), 5 * 60_000);
  return ws;
}
let onInvite, onTicket;
const httpBase = () => cfg.server.replace(/^wss:/, "https:").replace(/^ws:/, "http:");

/** Gửi file: mã hoá bằng khoá riêng, xin vé, PUT bản mã, rồi gửi khoá trong tin mã hoá. */
function sendFile(send, file) {
  const data = fs.readFileSync(file), key = crypto.randomBytes(32), sealed = seal(key, data);
  onTicket = async (t) => {
    const res = await fetch(`${httpBase()}/blob/${cfg.team}/${t.blob}?t=${t.token}`, { method: "PUT", body: sealed });
    if (res.status !== 201) return console.log("tải lên lỗi", res.status);
    const to = members.filter((m) => m.device !== device);
    send({ type: "msg", env: envelope({ file: { name: path.basename(file), size: data.length, blob: t.blob, key: b64(key) }, direct: false }, to) });
  };
  send({ type: "upload.request", size: sealed.length });
}

async function saveFile(f, sender) {
  const res = await fetch(`${httpBase()}/blob/${cfg.team}/${f.blob}`);
  if (res.status !== 200) return console.log("tải file lỗi", res.status);
  const plain = open(unb64(f.key), Buffer.from(await res.arrayBuffer()));
  const out = path.join(dir, `${who}-${path.basename(f.name)}`);
  fs.writeFileSync(out, plain);
  console.log(`[${sender?.name ?? "?"}] gửi file ${f.name} (${plain.length} byte) → ${out}`);
}

/** Admin: tạo mã mời qua kết nối đang có (in ra stdout). */
function inviteFrom(send, exit = false) {
  const secret = crypto.randomBytes(16).toString("hex");
  const hash = crypto.createHash("sha256").update(secret).digest("hex");
  onInvite = (f) => {
    if (f.hash !== hash) return;
    console.log("roost-team:" + b64url(Buffer.from(JSON.stringify({ s: cfg.server, t: cfg.team, k: secret, r: cfg.root })).toString("base64")));
    if (exit) process.exit(0);
  };
  send({ type: "invite.create", hash, exp: Date.now() + 24 * 3600_000 });
}

const server = process.env.TEAM_URL || cfg.server || "ws://localhost:8787";

switch (cmd) {
  case "create": {
    const team = rest[0];
    if (!/^[a-z0-9-]{3,64}$/.test(team ?? "")) usage();
    Object.assign(cfg, { server, team, root: device, name: displayName }); save();
    run({ hello: { create: record(team, { device, name: displayName, sign: signPub, agree: agreePub }) },
          onWelcome: () => console.log(`đã tạo team ${team}, mã máy ${device}`), approve: rest.includes("--approve") });
    break;
  }
  case "join": {
    const raw = (rest[0] ?? "").replace(/^roost-team:/, "");
    const inv = JSON.parse(fromUrl(raw).toString());
    Object.assign(cfg, { server: inv.s, team: inv.t, root: inv.r, name: displayName, invite: inv.k, joining: true }); save();
    run({ hello: { invite: inv.k, join: { name: displayName, agree: agreePub } },
          onWelcome: () => console.log(`đã vào team ${inv.t}`) });
    break;
  }
  case "listen":
    run({ hello: cfg.joining ? { join: { name: displayName, agree: agreePub } } : {}, approve: rest.includes("--approve") });
    break;
  case "invite":
    run({ onWelcome: (send) => inviteFrom(send, true) });
    break;
  case "send": {
    const [text, to] = rest;
    if (!text) usage();
    run({ onWelcome: (send) => setTimeout(() => {
      const recipients = members.filter((m) => m.device !== device && (!to || m.device === to));
      if (!recipients.length) { console.log("không có người nhận"); process.exit(0); }
      send({ type: "msg", env: envelope({ text, direct: Boolean(to) }, recipients) });
    }, 300) });
    break;
  }
  case "who":
    console.log(`máy ${who}: ${device}, vân tay ${fingerprint(device)}, team ${cfg.team ?? "(chưa có)"}, admin ${cfg.root ?? "-"}`);
    break;
  default: usage();
}
