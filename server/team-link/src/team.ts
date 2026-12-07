import { DurableObject } from "cloudflare:workers";
import {
  BLOB_ID, deviceID, frame, helloText, INVITE_TTL, MAX_BLOB, memberText, parseClient, QUEUE_MAX, QUEUE_TTL,
  removalText, sha256hex, verify, type ClientFrame, type Envelope, type Member, type ServerFrame,
} from "./protocol";

type Env = {
  BLOBS: R2Bucket;
  QUOTA: DurableObjectNamespace<import("./quota").Quota>;
  TEAM_DAILY_UPLOAD_MB?: string;
  TEAM_DAILY_UPLOADS?: string;
  GLOBAL_DAILY_UPLOAD_MB?: string;
  /** Server dùng thử: team mới chỉ chạy TRIAL_DAYS ngày, tối đa TRIAL_MAX_MEMBERS máy, hạn mức file riêng.
   *  Không đặt (hoặc 0) thì không giới hạn: server tự dựng của mỗi người. */
  TRIAL_DAYS?: string;
  TRIAL_MAX_MEMBERS?: string;
  TRIAL_DAILY_UPLOAD_MB?: string;
  TRIAL_DAILY_UPLOADS?: string;
};

/** Gắn vào từng WebSocket, sống qua lúc Durable Object ngủ. */
type Attachment =
  | { state: "new"; nonce: string }
  | { state: "pending"; device: string }
  | { state: "member"; device: string };

type JoinRequest = { device: string; name: string; sign: string; agree: string; ts: number };
// Mã cũ lưu hạn dùng dưới dạng số và chỉ dùng một lần.
type Invite = number | { exp: number };
type Queued = { ts: number; env: Envelope };
type Upload = { blob: string; size: number; exp: number };

const hex = (n: number) => [...crypto.getRandomValues(new Uint8Array(n))].map((x) => x.toString(16).padStart(2, "0")).join("");

/**
 * Một team = một Durable Object. Lưu: "root" (máy tạo team, admin duy nhất), "member:<id>",
 * "invite:<sha256>" (hạn dùng), "join:<id>" (yêu cầu vào team đang chờ duyệt),
 * "q:<id>:<msg>" (tin chờ máy offline), "up:<token>" (vé upload file một lần).
 */
export class Team extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(req: Request): Promise<Response> {
    const url = new URL(req.url);
    if (req.method === "PUT" && url.pathname.startsWith("/blob/")) return this.upload(req, url);
    if (req.headers.get("Upgrade") !== "websocket") return new Response("expected websocket", { status: 426 });
    // Tên team lấy từ URL (Worker đã kiểm tra), lưu lần đầu để ký/kiểm chữ ký.
    const team = new URL(req.url).pathname.split("/")[2];
    if (!(await this.ctx.storage.get("team"))) await this.ctx.storage.put("team", team);
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server);
    const nonce = crypto.randomUUID();
    server.serializeAttachment({ state: "new", nonce } satisfies Attachment);
    server.send(frame({ v: 1, type: "challenge", nonce }));
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws: WebSocket, raw: string | ArrayBuffer) {
    const f = parseClient(raw);
    if (!f) return this.reject(ws, "bad_frame");
    const me = ws.deserializeAttachment() as Attachment;
    if (f.type === "hello") {
      if (me.state !== "new") return this.reject(ws, "already_authed");
      return this.hello(ws, me.nonce, f);
    }
    if (me.state !== "member") return this.reject(ws, "unauthorized");
    const root = await this.root();
    const isRoot = me.device === root;

    switch (f.type) {
      case "msg": {
        if (f.env.from !== me.device) return this.reject(ws, "bad_sender");
        const out = frame({ v: 1, type: "msg", env: f.env });
        const delivered: string[] = [];
        for (const { ws: other, device } of this.members()) {
          if (device === me.device || !(device in f.env.keys)) continue;
          other.send(out);
          delivered.push(device);
        }
        // Máy là thành viên nhưng đang offline: giữ tin tới khi nó vào lại và ack.
        const queued: string[] = [];
        for (const device of f.transient ? [] : Object.keys(f.env.keys)) {
          if (device === me.device || delivered.includes(device) || !(await this.member(device))) continue;
          const waiting = await this.ctx.storage.list({ prefix: `q:${device}:`, limit: QUEUE_MAX });
          if (waiting.size >= QUEUE_MAX) continue;
          await this.ctx.storage.put(`q:${device}:${f.env.id}`, { ts: Date.now(), env: f.env } satisfies Queued);
          queued.push(device);
        }
        ws.send(frame({ v: 1, type: "sent", id: f.env.id, delivered, queued }));
        return;
      }
      case "ack": {
        await this.ctx.storage.delete(`q:${me.device}:${f.id}`);
        return;
      }
      case "upload.request": {
        // Hạn mức mỗi ngày (UTC): theo team (byte + số file) rồi toàn server (byte). Vượt thì báo lỗi, không đóng kết nối.
        const day = new Date().toISOString().slice(0, 10);
        const mb = (v: string | undefined, d: number) => (Number(v) > 0 ? Number(v) : d) * 1024 * 1024;
        const trial = (await this.trialUntil()) !== undefined;
        const teamBytes = mb(trial ? this.env.TRIAL_DAILY_UPLOAD_MB ?? this.env.TEAM_DAILY_UPLOAD_MB : this.env.TEAM_DAILY_UPLOAD_MB, 1024);
        const files = Number(trial ? this.env.TRIAL_DAILY_UPLOADS ?? this.env.TEAM_DAILY_UPLOADS : this.env.TEAM_DAILY_UPLOADS);
        const teamFiles = files > 0 ? files : 200;
        const used = (await this.ctx.storage.get<{ bytes: number; files: number }>(`quota:${day}`)) ?? { bytes: 0, files: 0 };
        const refuse = (code: string) => ws.send(frame({ v: 1, type: "error", code, ...(f.rid ? { rid: f.rid } : {}) }));
        if (used.bytes + f.size > teamBytes || used.files >= teamFiles) return refuse("quota_team");
        const global = this.env.QUOTA.get(this.env.QUOTA.idFromName("global"));
        if (!(await global.reserve(f.size, mb(this.env.GLOBAL_DAILY_UPLOAD_MB, 5120)))) return refuse("quota_server");
        await this.ctx.storage.put(`quota:${day}`, { bytes: used.bytes + f.size, files: used.files + 1 });
        const stale = [...(await this.ctx.storage.list({ prefix: "quota:" })).keys()].filter((k) => k !== `quota:${day}`);
        if (stale.length) await this.ctx.storage.delete(stale);
        const blob = hex(16), token = hex(16);
        await this.ctx.storage.put(`up:${token}`, { blob, size: f.size, exp: Date.now() + 10 * 60_000 } satisfies Upload);
        ws.send(frame({ v: 1, type: "upload.ticket", blob, token, size: f.size, ...(f.rid ? { rid: f.rid } : {}) }));
        return;
      }
      case "invite.create": {
        if (!isRoot) return this.reject(ws, "not_admin");
        const exp = Math.min(f.exp, Date.now() + INVITE_TTL);
        await this.ctx.storage.put(`invite:${f.hash}`, { exp } satisfies Invite);
        ws.send(frame({ v: 1, type: "invite.ok", hash: f.hash }));
        return;
      }
      case "member.add": {
        if (!isRoot) return this.reject(ws, "not_admin");
        const m = f.member;
        const join = await this.ctx.storage.get<JoinRequest>(`join:${m.device}`);
        const rootMember = await this.member(root!);
        // Chỉ duyệt đúng máy đã xin vào (cùng khoá), và phải có chữ ký của admin.
        const cap = this.trialMaxMembers();
        if (cap && (await this.trialUntil()) !== undefined && (await this.allMembers()).length >= cap) {
          ws.send(frame({ v: 1, type: "error", code: "trial_members" }));
          return;
        }
        if (!join || join.sign !== m.sign || join.agree !== m.agree || m.by !== root
            || !rootMember || !(await verify(rootMember.sign, memberText(await this.team(), m), m.sig))) {
          ws.send(frame({ v: 1, type: "error", code: "bad_member" }));
          return;
        }
        await this.ctx.storage.put(`member:${m.device}`, m);
        await this.ctx.storage.delete(`join:${m.device}`);
        const until = await this.trialUntil();
        const trialInfo = until !== undefined ? { trial: until, maxMembers: cap } : {};
        for (const p of this.sockets()) {
          if (p.a.state === "pending" && p.a.device === m.device) {
            p.ws.serializeAttachment({ state: "member", device: m.device } satisfies Attachment);
            p.ws.send(frame({ v: 1, type: "welcome", device: m.device, root: root!, transient: true, ...trialInfo }));
          }
        }
        await this.broadcastMembers();
        this.broadcastPresence();
        return;
      }
      case "join.deny": {
        if (!isRoot) return this.reject(ws, "not_admin");
        await this.ctx.storage.delete(`join:${f.device}`);
        for (const p of this.sockets()) {
          if (p.a.state === "pending" && p.a.device === f.device) this.reject(p.ws, "denied");
        }
        ws.send(frame({ v: 1, type: "join.closed", device: f.device }));
        return;
      }
      case "member.remove": {
        if (!isRoot) return this.reject(ws, "not_admin");
        const r = f.removal;
        const rootMember = await this.member(root!);
        if (r.device === root || !rootMember
            || !(await verify(rootMember.sign, removalText(await this.team(), r), r.sig))) {
          ws.send(frame({ v: 1, type: "error", code: "bad_removal" }));
          return;
        }
        await this.ctx.storage.delete(`member:${r.device}`);
        const left = await this.ctx.storage.list({ prefix: `q:${r.device}:` });
        await this.ctx.storage.delete([...left.keys()]);
        const note = frame({ v: 1, type: "removed", removal: r });
        for (const p of this.sockets()) {
          if (p.a.state !== "member") continue;
          if (p.a.device === r.device) { p.ws.send(note); p.ws.close(4002, "removed"); }
          else p.ws.send(note);
        }
        await this.broadcastMembers();
        this.broadcastPresence();
        return;
      }
    }
  }

  private async hello(ws: WebSocket, nonce: string, f: Extract<ClientFrame, { type: "hello" }>) {
    const team = await this.team();
    if (f.device !== (await deviceID(f.sign)) || !(await verify(f.sign, helloText(team, nonce), f.sig))) {
      return this.reject(ws, "unauthorized");
    }
    let root = await this.root();

    // Người tạo team nối lại mà chưa kịp nhận welcome (vẫn gửi create): coi như vào bình thường.
    if (f.create && !(root && root === f.device)) {
      const c = f.create;
      if (root) return this.reject(ws, "team_exists");
      if (c.device !== f.device || c.by !== f.device || c.sign !== f.sign
          || !(await verify(f.sign, memberText(team, c), c.sig))) return this.reject(ws, "bad_member");
      await this.ctx.storage.put("root", f.device);
      // Team cũ (tạo trước khi có hạn dùng thử) không có "created": không bị giới hạn.
      await this.ctx.storage.put("created", Date.now());
      await this.ctx.storage.put(`member:${f.device}`, c);
      root = f.device;
    }

    const until = await this.trialUntil();
    if (until !== undefined && Date.now() > until) return this.reject(ws, "trial_expired");

    const existing = await this.member(f.device);
    if (existing && existing.sign === f.sign) return this.admit(ws, f.device, root!);

    if (!root || !f.join) return this.reject(ws, root ? "unauthorized" : "no_team");
    let request = await this.ctx.storage.get<JoinRequest>(`join:${f.device}`);
    if (f.invite) {
      const key = `invite:${await sha256hex(f.invite)}`;
      const join = { device: f.device, name: f.join.name, sign: f.sign, agree: f.join.agree, ts: Date.now() };
      request = await this.ctx.storage.transaction(async (txn) => {
        const invite = await txn.get<Invite>(key);
        const exp = typeof invite === "number" ? invite : invite?.exp;
        if (exp === undefined || exp <= Date.now()) return undefined;
        if (typeof invite === "number") await txn.delete(key);
        await txn.put(`join:${f.device}`, join);
        return join;
      });
      if (!request) return this.reject(ws, "invite_invalid");
    } else if (!request || request.sign !== f.sign) {
      return this.reject(ws, "unauthorized");
    }
    ws.serializeAttachment({ state: "pending", device: f.device } satisfies Attachment);
    ws.send(frame({ v: 1, type: "pending" }));
    const note = frame({ v: 1, type: "join.request", ...request });
    for (const p of this.members()) if (p.device === root) p.ws.send(note);
  }

  /** Thành viên vào: danh sách thành viên, yêu cầu đang chờ (nếu là admin), ai online. */
  private async admit(ws: WebSocket, device: string, root: string) {
    for (const p of this.members()) {
      if (p.device === device && p.ws !== ws) p.ws.close(4001, "replaced");
    }
    ws.serializeAttachment({ state: "member", device } satisfies Attachment);
    const trial = await this.trialUntil();
    ws.send(frame({ v: 1, type: "welcome", device, root, transient: true,
                    ...(trial !== undefined ? { trial, maxMembers: this.trialMaxMembers() } : {}) }));
    ws.send(frame({ v: 1, type: "members", members: await this.allMembers() }));
    // Tin gửi lúc máy này offline (cũ hơn 7 ngày thì bỏ).
    const waiting = await this.ctx.storage.list<Queued>({ prefix: `q:${device}:` });
    const expired: string[] = [];
    const fresh = [...waiting.entries()].filter(([k, q]) => {
      if (q.ts < Date.now() - QUEUE_TTL) { expired.push(k); return false; }
      return true;
    }).sort((a, b) => a[1].ts - b[1].ts);
    if (expired.length) await this.ctx.storage.delete(expired);
    for (const [, q] of fresh) ws.send(frame({ v: 1, type: "msg", env: q.env }));
    if (device === root) {
      const joins = await this.ctx.storage.list<JoinRequest>({ prefix: "join:" });
      for (const j of joins.values()) ws.send(frame({ v: 1, type: "join.request", ...j }));
    }
    this.broadcastPresence();
  }

  /** PUT /blob/<team>/<blob>?t=<vé>: lưu file đã mã hoá vào R2. Vé dùng một lần, hết hạn sau 10 phút. */
  private async upload(req: Request, url: URL): Promise<Response> {
    const blob = url.pathname.split("/")[3] ?? "";
    const token = url.searchParams.get("t") ?? "";
    if (!BLOB_ID.test(blob) || !/^[0-9a-f]{32}$/.test(token)) return new Response("bad request", { status: 400 });
    const ticket = await this.ctx.storage.get<Upload>(`up:${token}`);
    await this.ctx.storage.delete(`up:${token}`);
    const length = Number(req.headers.get("Content-Length") ?? "-1");
    if (!ticket || ticket.blob !== blob || ticket.exp < Date.now()) return new Response("forbidden", { status: 403 });
    if (!(length > 0 && length <= ticket.size && length <= MAX_BLOB) || !req.body) return new Response("too large", { status: 413 });
    await this.env.BLOBS.put(`${await this.team()}/${blob}`, req.body, { httpMetadata: { contentType: "application/octet-stream" } });
    return new Response(null, { status: 201 });
  }

  async webSocketClose(ws: WebSocket, code: number) {
    try { ws.close(code === 1005 || code === 1006 ? 1000 : code, "bye"); } catch {}
    this.broadcastPresence(ws);
  }

  async webSocketError(ws: WebSocket) {
    this.broadcastPresence(ws);
  }

  // MARK: Tiện ích

  /** Hết hạn dùng thử (ms), hoặc undefined nếu server không có dùng thử / team tạo trước đó. */
  private async trialUntil(): Promise<number | undefined> {
    const days = Number(this.env.TRIAL_DAYS);
    if (!(days > 0)) return undefined;
    const created = await this.ctx.storage.get<number>("created");
    return created === undefined ? undefined : created + days * 86_400_000;
  }

  private trialMaxMembers(): number | undefined {
    const n = Number(this.env.TRIAL_MAX_MEMBERS);
    return n > 0 ? n : undefined;
  }

  private async team(): Promise<string> { return (await this.ctx.storage.get<string>("team"))!; }
  private async root(): Promise<string | undefined> { return this.ctx.storage.get<string>("root"); }
  private async member(device: string): Promise<Member | undefined> { return this.ctx.storage.get<Member>(`member:${device}`); }
  private async allMembers(): Promise<Member[]> {
    return [...(await this.ctx.storage.list<Member>({ prefix: "member:" })).values()];
  }

  private sockets(except?: WebSocket): { ws: WebSocket; a: Attachment }[] {
    const list: { ws: WebSocket; a: Attachment }[] = [];
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === except || ws.readyState !== WebSocket.OPEN) continue;
      const a = ws.deserializeAttachment() as Attachment | null;
      if (a) list.push({ ws, a });
    }
    return list;
  }

  private members(except?: WebSocket): { ws: WebSocket; device: string }[] {
    return this.sockets(except).flatMap((p) => (p.a.state === "member" ? [{ ws: p.ws, device: p.a.device }] : []));
  }

  private async broadcastMembers() {
    const msg = frame({ v: 1, type: "members", members: await this.allMembers() });
    for (const { ws } of this.members()) ws.send(msg);
  }

  private broadcastPresence(except?: WebSocket) {
    const list = this.members(except);
    const msg = frame({ v: 1, type: "presence", online: [...new Set(list.map((p) => p.device))] });
    for (const { ws } of list) ws.send(msg);
  }

  private reject(ws: WebSocket, code: string) {
    ws.send(frame({ v: 1, type: "error", code } satisfies ServerFrame));
    ws.close(4000, code);
  }
}
