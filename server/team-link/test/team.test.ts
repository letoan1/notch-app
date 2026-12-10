import { env } from "cloudflare:workers";
import { runInDurableObject, SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import { b64, deviceID, envelopeText, helloText, memberText, removalText, sha256hex, type Member } from "../src/protocol";

type Frame = { type: string; [k: string]: any };

/** Máy thử: khoá Ed25519 thật, ký giống Roost. */
async function identity(name: string) {
  const kp = (await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const sign = b64.encode(new Uint8Array((await crypto.subtle.exportKey("raw", kp.publicKey)) as ArrayBuffer));
  const agree = b64.encode(crypto.getRandomValues(new Uint8Array(32)));
  const device = await deviceID(sign);
  const signText = async (t: string) =>
    b64.encode(new Uint8Array(await crypto.subtle.sign("Ed25519", kp.privateKey, new TextEncoder().encode(t))));
  return { name, sign, agree, device, signText };
}
type Id = Awaited<ReturnType<typeof identity>>;

async function memberRecord(team: string, who: Id, by: Id): Promise<Member> {
  const m = { device: who.device, name: who.name, sign: who.sign, agree: who.agree, by: by.device, ts: Date.now() };
  return { ...m, sig: await by.signText(memberText(team, m)) };
}

async function connect(team: string) {
  const res = await SELF.fetch(`https://relay.test/team/${team}`, { headers: { Upgrade: "websocket" } });
  expect(res.status).toBe(101);
  const ws = res.webSocket!;
  const inbox: Frame[] = [];
  const waiters: (() => void)[] = [];
  let closed: number | null = null;
  ws.addEventListener("message", (e) => { inbox.push(JSON.parse(e.data as string)); waiters.splice(0).forEach((w) => w()); });
  ws.addEventListener("close", (e) => { closed = e.code; waiters.splice(0).forEach((w) => w()); });
  ws.accept();
  const tick = () => new Promise<void>((r) => { waiters.push(r); setTimeout(r, 40); });
  async function next(type: string, match: (f: Frame) => boolean = () => true): Promise<Frame> {
    for (let i = 0; i < 60; i++) {
      const at = inbox.findIndex((f) => f.type === type && match(f));
      if (at >= 0) return inbox.splice(at, 1)[0];
      await tick();
    }
    throw new Error(`timeout waiting for ${type}; got ${JSON.stringify(inbox)}`);
  }
  const send = (f: object) => ws.send(JSON.stringify({ v: 1, ...f }));
  async function waitClosed() { for (let i = 0; i < 60 && closed === null; i++) await tick(); return closed; }
  const nonce = (await next("challenge")).nonce as string;
  return { ws, inbox, next, send, waitClosed, nonce };
}
type Conn = Awaited<ReturnType<typeof connect>>;

async function hello(c: Conn, team: string, who: Id, extra: object = {}) {
  c.send({ type: "hello", device: who.device, sign: who.sign, sig: await who.signText(helloText(team, c.nonce)), ...extra });
}

/** Tạo team: who là admin. */
async function create(team: string, who: Id) {
  const c = await connect(team);
  await hello(c, team, who, { create: await memberRecord(team, who, who) });
  await c.next("welcome");
  return c;
}

/** Mời + xin vào + admin duyệt. Trả về kết nối của người mới. */
async function invite(team: string, admin: Id, adminConn: Conn, who: Id) {
  const secret = [...crypto.getRandomValues(new Uint8Array(16))].map((x) => x.toString(16).padStart(2, "0")).join("");
  adminConn.send({ type: "invite.create", hash: await sha256hex(secret), exp: Date.now() + 3600_000 });
  await adminConn.next("invite.ok");
  const c = await connect(team);
  await hello(c, team, who, { invite: secret, join: { name: who.name, agree: who.agree } });
  await c.next("pending");
  await adminConn.next("join.request", (f) => f.device === who.device);
  adminConn.send({ type: "member.add", member: await memberRecord(team, who, admin) });
  await c.next("welcome");
  return { conn: c, secret };
}

describe("route", () => {
  it("404 cho team id sai", async () => {
    const res = await SELF.fetch("https://relay.test/team/BAD_ID!", { headers: { Upgrade: "websocket" } });
    expect(res.status).toBe(404);
  });
  it("426 khi không phải websocket", async () => {
    expect((await SELF.fetch("https://relay.test/team/team-a")).status).toBe(426);
  });
});

describe("hello", () => {
  it("chữ ký sai thì bị đóng", async () => {
    const a = await identity("A"), b = await identity("B");
    const c = await connect("t-sig");
    c.send({ type: "hello", device: a.device, sign: a.sign, sig: await b.signText(helloText("t-sig", c.nonce)) });
    expect((await c.next("error")).code).toBe("unauthorized");
    expect(await c.waitClosed()).toBe(4000);
  });

  it("mã máy không khớp khoá thì bị đóng", async () => {
    const a = await identity("A"), b = await identity("B");
    const c = await connect("t-dev");
    c.send({ type: "hello", device: b.device, sign: a.sign, sig: await a.signText(helloText("t-dev", c.nonce)) });
    expect((await c.next("error")).code).toBe("unauthorized");
  });

  it("máy lạ không có lời mời thì bị đóng", async () => {
    const a = await identity("A"), x = await identity("X");
    await create("t-stranger", a);
    const c = await connect("t-stranger");
    await hello(c, "t-stranger", x, { join: { name: "X", agree: x.agree } });
    expect((await c.next("error")).code).toBe("unauthorized");
  });

  it("không tạo được team đã có", async () => {
    const a = await identity("A"), x = await identity("X");
    await create("t-taken", a);
    const c = await connect("t-taken");
    await hello(c, "t-taken", x, { create: await memberRecord("t-taken", x, x) });
    expect((await c.next("error")).code).toBe("team_exists");
  });

  it("gửi msg trước hello thì bị đóng", async () => {
    const c = await connect("t-early");
    c.send({ type: "invite.create", hash: "0".repeat(64), exp: 1 });
    expect((await c.next("error")).code).toBe("unauthorized");
  });

  it("gói rác thì bị đóng", async () => {
    const c = await connect("t-junk");
    c.ws.send("{not json");
    expect((await c.next("error")).code).toBe("bad_frame");
  });
});

describe("mời và duyệt", () => {
  it("admin duyệt thì người mới nhận danh sách thành viên", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-join", a);
    const { conn: bc } = await invite("t-join", a, ac, b);
    const list = await bc.next("members", (f) => f.members.length === 2);
    expect(list.members.map((m: Member) => m.device).sort()).toEqual([a.device, b.device].sort());
  });

  it("hai máy dùng cùng mã mời và được admin duyệt riêng", async () => {
    const team = "t-shared-invite";
    const a = await identity("A"), b = await identity("B"), c = await identity("C");
    const ac = await create(team, a);
    const secret = "ab".repeat(16);
    ac.send({ type: "invite.create", hash: await sha256hex(secret), exp: Date.now() + 60_000 });
    await ac.next("invite.ok");
    const bc = await connect(team), cc = await connect(team);
    await Promise.all([
      hello(bc, team, b, { invite: secret, join: { name: b.name, agree: b.agree } }),
      hello(cc, team, c, { invite: secret, join: { name: c.name, agree: c.agree } }),
    ]);
    await bc.next("pending");
    await cc.next("pending");
    await ac.next("join.request", (f) => f.device === b.device);
    await ac.next("join.request", (f) => f.device === c.device);

    ac.send({ type: "member.add", member: await memberRecord(team, b, a) });
    await bc.next("welcome");
    expect((await ac.next("members", (f) => f.members.length === 2)).members.map((m: Member) => m.device))
      .not.toContain(c.device);
    ac.send({ type: "member.add", member: await memberRecord(team, c, a) });
    await cc.next("welcome");
    expect((await cc.next("members", (f) => f.members.length === 3)).members.map((m: Member) => m.device).sort())
      .toEqual([a.device, b.device, c.device].sort());
  });

  it("mã mời tạo trước khi cập nhật relay vẫn chỉ dùng một lần", async () => {
    const team = "t-once";
    const a = await identity("A"), b = await identity("B"), c = await identity("C");
    const ac = await create(team, a);
    const secret = "ac".repeat(16);
    const key = `invite:${await sha256hex(secret)}`;
    const { TEAM } = env as { TEAM: DurableObjectNamespace };
    await runInDurableObject(TEAM.get(TEAM.idFromName(team)), (_, ctx) => ctx.storage.put(key, Date.now() + 60_000));
    const bc = await connect(team), cc = await connect(team);
    await hello(bc, team, b, { invite: secret, join: { name: b.name, agree: b.agree } });
    await bc.next("pending");
    await ac.next("join.request", (f) => f.device === b.device);
    await hello(cc, team, c, { invite: secret, join: { name: c.name, agree: c.agree } });
    expect((await cc.next("error")).code).toBe("invite_invalid");
  });

  it("mã mời hết hạn bị từ chối", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-exp", a);
    const secret = "ab".repeat(16);
    ac.send({ type: "invite.create", hash: await sha256hex(secret), exp: Date.now() - 1 });
    await ac.next("invite.ok");
    const bc = await connect("t-exp");
    await hello(bc, "t-exp", b, { invite: secret, join: { name: "B", agree: b.agree } });
    expect((await bc.next("error")).code).toBe("invite_invalid");
  });

  it("admin đang offline vẫn thấy yêu cầu khi vào lại", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-later", a);
    const secret = "cd".repeat(16);
    ac.send({ type: "invite.create", hash: await sha256hex(secret), exp: Date.now() + 60_000 });
    await ac.next("invite.ok");
    ac.ws.close(1000);
    const bc = await connect("t-later");
    await hello(bc, "t-later", b, { invite: secret, join: { name: "B", agree: b.agree } });
    await bc.next("pending");
    const ac2 = await connect("t-later");
    await hello(ac2, "t-later", a);
    expect((await ac2.next("join.request")).device).toBe(b.device);
  });

  it("bản ghi thành viên không có chữ ký admin bị từ chối", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-forge", a);
    const secret = "ef".repeat(16);
    ac.send({ type: "invite.create", hash: await sha256hex(secret), exp: Date.now() + 60_000 });
    await ac.next("invite.ok");
    const bc = await connect("t-forge");
    await hello(bc, "t-forge", b, { invite: secret, join: { name: "B", agree: b.agree } });
    await ac.next("join.request");
    ac.send({ type: "member.add", member: await memberRecord("t-forge", b, b) });
    expect((await ac.next("error")).code).toBe("bad_member");
  });

  it("người không phải admin không mời được", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-notadmin", a);
    const { conn: bc } = await invite("t-notadmin", a, ac, b);
    bc.send({ type: "invite.create", hash: "1".repeat(64), exp: Date.now() + 1000 });
    expect((await bc.next("error")).code).toBe("not_admin");
  });

  it("admin từ chối thì người xin bị đóng", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-deny", a);
    const secret = "12".repeat(16);
    ac.send({ type: "invite.create", hash: await sha256hex(secret), exp: Date.now() + 60_000 });
    await ac.next("invite.ok");
    const bc = await connect("t-deny");
    await hello(bc, "t-deny", b, { invite: secret, join: { name: "B", agree: b.agree } });
    await ac.next("join.request");
    ac.send({ type: "join.deny", device: b.device });
    expect((await bc.next("error")).code).toBe("denied");
  });
});

describe("tin nhắn và thành viên", () => {
  async function envFor(team: string, from: Id, to: Id[], id: string) {
    const keys = Object.fromEntries(to.map((t) => [t.device, b64.encode(new Uint8Array(48))]));
    const e = { id, from: from.device, ts: Date.now(), box: b64.encode(new Uint8Array(40)), keys };
    return { ...e, sig: await from.signText(envelopeText(team, e)) };
  }

  it("chỉ tới máy có khoá trong keys", async () => {
    const a = await identity("A"), b = await identity("B"), c = await identity("C");
    const ac = await create("t-msg", a);
    const { conn: bc } = await invite("t-msg", a, ac, b);
    const { conn: cc } = await invite("t-msg", a, ac, c);
    ac.send({ type: "msg", env: await envFor("t-msg", a, [c], "m1") });
    expect((await ac.next("sent", (f) => f.id === "m1")).delivered).toEqual([c.device]);
    expect((await cc.next("msg")).env.id).toBe("m1");
    await new Promise((r) => setTimeout(r, 100));
    expect(bc.inbox.some((f) => f.type === "msg")).toBe(false);
  });

  it("giả người gửi thì bị đóng", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-spoof", a);
    const { conn: bc } = await invite("t-spoof", a, ac, b);
    bc.send({ type: "msg", env: await envFor("t-spoof", a, [a], "m2") });
    expect((await bc.next("error")).code).toBe("bad_sender");
  });

  it("presence chỉ có thành viên, cập nhật khi vào ra", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-pres", a);
    const { conn: bc } = await invite("t-pres", a, ac, b);
    await ac.next("presence", (f) => f.online.length === 2);
    bc.ws.close(1000);
    expect((await ac.next("presence", (f) => f.online.length === 1)).online).toEqual([a.device]);
  });

  it("cùng máy nối lại thì kết nối cũ bị đóng", async () => {
    const a = await identity("A");
    const old = await create("t-replace", a);
    const c = await connect("t-replace");
    await hello(c, "t-replace", a);
    await c.next("welcome");
    expect(await old.waitClosed()).toBe(4001);
  });

  it("admin gỡ thành viên: máy đó bị đóng, người khác nhận removed", async () => {
    const a = await identity("A"), b = await identity("B"), c = await identity("C");
    const ac = await create("t-rm", a);
    const { conn: bc } = await invite("t-rm", a, ac, b);
    const { conn: cc } = await invite("t-rm", a, ac, c);
    const r = { device: b.device, ts: Date.now() };
    ac.send({ type: "member.remove", removal: { ...r, sig: await a.signText(removalText("t-rm", r)) } });
    expect(await bc.waitClosed()).toBe(4002);
    expect((await cc.next("removed")).removal.device).toBe(b.device);
    const list = await cc.next("members", (f) => f.members.length === 2);
    expect(list.members.some((m: Member) => m.device === b.device)).toBe(false);
  });
});

describe("hàng đợi offline", () => {
  async function env(team: string, from: Id, to: Id[], id: string) {
    const keys = Object.fromEntries(to.map((t) => [t.device, b64.encode(new Uint8Array(48))]));
    const e = { id, from: from.device, ts: Date.now(), box: b64.encode(new Uint8Array(40)), keys };
    return { ...e, sig: await from.signText(envelopeText(team, e)) };
  }

  it("máy offline nhận tin khi vào lại, ack thì không nhận lại", async () => {
    const a = await identity("A"), b = await identity("B");
    const ac = await create("t-q", a);
    const { conn: bc } = await invite("t-q", a, ac, b);
    bc.ws.close(1000);
    await ac.next("presence", (f) => f.online.length === 1);
    ac.send({ type: "msg", transient: true, env: await env("t-q", a, [b], "status1") });
    expect((await ac.next("sent", (f) => f.id === "status1")).queued).toEqual([]);
    ac.send({ type: "msg", env: await env("t-q", a, [b], "q1") });
    const sent = await ac.next("sent", (f) => f.id === "q1");
    expect(sent.delivered).toEqual([]);
    expect(sent.queued).toEqual([b.device]);

    const b2 = await connect("t-q");
    await hello(b2, "t-q", b);
    expect((await b2.next("msg")).env.id).toBe("q1");
    b2.send({ type: "ack", id: "q1" });
    await new Promise((r) => setTimeout(r, 50));
    b2.ws.close(1000);

    const b3 = await connect("t-q");
    await hello(b3, "t-q", b);
    await b3.next("welcome");
    await new Promise((r) => setTimeout(r, 100));
    expect(b3.inbox.some((f) => f.type === "msg")).toBe(false);
  });

  it("không giữ tin cho máy không phải thành viên", async () => {
    const a = await identity("A"), x = await identity("X");
    const ac = await create("t-q2", a);
    ac.send({ type: "msg", env: await env("t-q2", a, [x], "q2") });
    expect((await ac.next("sent", (f) => f.id === "q2")).queued).toEqual([]);
  });
});

describe("file", () => {
  it("vé upload: PUT rồi GET ra đúng nội dung, vé chỉ dùng một lần", async () => {
    const a = await identity("A");
    const ac = await create("t-file", a);
    const body = crypto.getRandomValues(new Uint8Array(1000));
    ac.send({ type: "upload.request", size: body.byteLength });
    const t = await ac.next("upload.ticket");
    const url = `https://relay.test/blob/t-file/${t.blob}?t=${t.token}`;
    expect((await SELF.fetch(url, { method: "PUT", body })).status).toBe(201);
    const got = await SELF.fetch(`https://relay.test/blob/t-file/${t.blob}`);
    expect(new Uint8Array(await got.arrayBuffer())).toEqual(body);
    expect((await SELF.fetch(url, { method: "PUT", body })).status).toBe(403);
  });

  it("sai vé thì 403, lớn hơn kích thước đã xin thì 413", async () => {
    const a = await identity("A");
    const ac = await create("t-file2", a);
    ac.send({ type: "upload.request", size: 10 });
    const t = await ac.next("upload.ticket");
    const bad = await SELF.fetch(`https://relay.test/blob/t-file2/${t.blob}?t=${"0".repeat(32)}`, { method: "PUT", body: new Uint8Array(5) });
    expect(bad.status).toBe(403);
    const big = await SELF.fetch(`https://relay.test/blob/t-file2/${t.blob}?t=${t.token}`, { method: "PUT", body: new Uint8Array(50) });
    expect(big.status).toBe(413);
  });

  it("file không có thì 404", async () => {
    expect((await SELF.fetch(`https://relay.test/blob/t-file3/${"a".repeat(32)}`)).status).toBe(404);
  });
});

describe("sửa sau review", () => {
  it("người tạo team gửi lại create khi nối lại thì vẫn vào được", async () => {
    const a = await identity("A");
    const first = await create("t-recreate", a);
    first.ws.close(1000);
    const again = await connect("t-recreate");
    await hello(again, "t-recreate", a, { create: await memberRecord("t-recreate", a, a) });
    expect((await again.next("welcome")).root).toBe(a.device);
  });

  it("vé upload trả lại đúng rid", async () => {
    const a = await identity("A");
    const ac = await create("t-rid", a);
    ac.send({ type: "upload.request", size: 10, rid: "abc123" });
    expect((await ac.next("upload.ticket")).rid).toBe("abc123");
  });
});

describe("hạn mức tải file", () => {
  it("vượt hạn mức byte của team thì báo quota_team, vẫn giữ kết nối", async () => {
    const a = await identity("A");
    const ac = await create("t-quota", a);
    ac.send({ type: "upload.request", size: 700_000, rid: "r1" });
    await ac.next("upload.ticket");
    ac.send({ type: "upload.request", size: 700_000, rid: "r2" });
    const e = await ac.next("error");
    expect(e).toMatchObject({ code: "quota_team", rid: "r2" });
    ac.send({ type: "upload.request", size: 1000, rid: "r3" });
    expect((await ac.next("upload.ticket")).rid).toBe("r3");
  });

  it("vượt số file của team thì báo quota_team", async () => {
    const a = await identity("A");
    const ac = await create("t-quota2", a);
    for (const r of ["a", "b", "c"]) { ac.send({ type: "upload.request", size: 10, rid: r }); await ac.next("upload.ticket"); }
    ac.send({ type: "upload.request", size: 10, rid: "d" });
    expect((await ac.next("error")).code).toBe("quota_team");
  });

  it("nhiều team cộng lại vượt hạn mức toàn server thì báo quota_server", async () => {
    const codes: string[] = [];
    for (const t of ["t-g1", "t-g2", "t-g3"]) {
      const who = await identity(t);
      const c = await create(t, who);
      c.send({ type: "upload.request", size: 900_000, rid: "x" });
      const f = await c.next("upload.ticket", () => true).catch(async () => c.next("error"));
      codes.push(f.type === "error" ? f.code : "ok");
    }
    expect(codes).toContain("quota_server");
  });
});

describe("dùng thử", () => {
  it("team mới nhận hạn dùng thử và số máy tối đa trong welcome", async () => {
    const a = await identity("A");
    const c = await connect("t-trial-info");
    await hello(c, "t-trial-info", a, { create: await memberRecord("t-trial-info", a, a) });
    const w = await c.next("welcome");
    expect(w.trial).toBeGreaterThan(Date.now() + 13 * 86_400_000);
    expect(w.maxMembers).toBe(3);
  });

  it("đủ số máy thì admin không duyệt thêm được", async () => {
    const [a, b, c, d] = await Promise.all(["A", "B", "C", "D"].map(identity));
    const ac = await create("t-trial-cap", a);
    await invite("t-trial-cap", a, ac, b);
    await invite("t-trial-cap", a, ac, c);
    const secret = "f".repeat(32);
    ac.send({ type: "invite.create", hash: await sha256hex(secret), exp: Date.now() + 3600_000 });
    await ac.next("invite.ok");
    const dc = await connect("t-trial-cap");
    await hello(dc, "t-trial-cap", d, { invite: secret, join: { name: d.name, agree: d.agree } });
    await dc.next("pending");
    await ac.next("join.request", (f) => f.device === d.device);
    ac.send({ type: "member.add", member: await memberRecord("t-trial-cap", d, a) });
    expect((await ac.next("error")).code).toBe("trial_members");
  });

  it("hết hạn thì không vào được, team cũ không có hạn", async () => {
    const a = await identity("A");
    const ac = await create("t-trial-end", a);
    ac.ws.close();
    const { TEAM } = env as { TEAM: DurableObjectNamespace };
    await runInDurableObject(TEAM.get(TEAM.idFromName("t-trial-end")), async (_o, state) => {
      await state.storage.put("created", Date.now() - 15 * 86_400_000);
    });
    const again = await connect("t-trial-end");
    await hello(again, "t-trial-end", a);
    expect((await again.next("error")).code).toBe("trial_expired");

    const b = await identity("B");
    const bc = await create("t-legacy", b);
    bc.ws.close();
    await runInDurableObject(TEAM.get(TEAM.idFromName("t-legacy")), async (_o, state) => {
      await state.storage.delete("created");
    });
    const back = await connect("t-legacy");
    await hello(back, "t-legacy", b);
    const w = await back.next("welcome");
    expect(w.trial).toBeUndefined();
  });
});
