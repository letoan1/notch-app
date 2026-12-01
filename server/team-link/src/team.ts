import { DurableObject } from "cloudflare:workers";
import { frame, parseClient, type Peer } from "./protocol";

type Env = { DEV_TOKEN?: string };

/** Gắn vào từng WebSocket, sống qua lúc Durable Object ngủ (hibernation). */
type Attachment = { authed: false } | { authed: true; device: string; name: string };

/** Một team = một Durable Object giữ mọi kết nối của team đó. */
export class Team extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    // "ping" được trả "pong" mà không đánh thức object.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(req: Request): Promise<Response> {
    if (req.headers.get("Upgrade") !== "websocket") return new Response("expected websocket", { status: 426 });
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ authed: false } satisfies Attachment);
    server.send(frame({ v: 1, type: "challenge", nonce: crypto.randomUUID() }));
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws: WebSocket, raw: string | ArrayBuffer) {
    const f = parseClient(raw);
    if (!f) return this.reject(ws, "bad_frame");
    const me = ws.deserializeAttachment() as Attachment;

    if (f.type === "hello") {
      if (me.authed) return this.reject(ws, "already_authed");
      if (!this.tokenOK(f.token)) return this.reject(ws, "unauthorized");
      // Cùng máy nối lại: đóng kết nối cũ.
      for (const old of this.peers()) {
        if (old.peer.device === f.device) old.ws.close(4001, "replaced");
      }
      ws.serializeAttachment({ authed: true, device: f.device, name: f.name } satisfies Attachment);
      ws.send(frame({ v: 1, type: "welcome", device: f.device }));
      this.broadcastPresence();
      return;
    }

    if (!me.authed) return this.reject(ws, "unauthorized");

    // f.type === "msg": chuyển nguyên, server gắn from + ts.
    const out = frame({ v: 1, type: "msg", id: f.id, from: me.device, ts: Date.now(), body: f.body });
    const targets = f.to ? new Set(f.to) : null;
    const delivered: string[] = [];
    for (const { ws: other, peer } of this.peers()) {
      if (peer.device === me.device) continue;
      if (targets && !targets.has(peer.device)) continue;
      other.send(out);
      delivered.push(peer.device);
    }
    ws.send(frame({ v: 1, type: "sent", id: f.id, delivered }));
  }

  async webSocketClose(ws: WebSocket, code: number) {
    // Đóng phía server sau khi client đóng; 1005/1006 không gửi lại được.
    try { ws.close(code === 1005 || code === 1006 ? 1000 : code, "bye"); } catch {}
    this.broadcastPresence(ws);
  }

  async webSocketError(ws: WebSocket) {
    this.broadcastPresence(ws);
  }

  private peers(except?: WebSocket): { ws: WebSocket; peer: Peer }[] {
    const list: { ws: WebSocket; peer: Peer }[] = [];
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === except || ws.readyState !== WebSocket.OPEN) continue;
      const a = ws.deserializeAttachment() as Attachment | null;
      if (a?.authed) list.push({ ws, peer: { device: a.device, name: a.name } });
    }
    return list;
  }

  private broadcastPresence(except?: WebSocket) {
    const list = this.peers(except);
    const msg = frame({ v: 1, type: "presence", peers: list.map((p) => p.peer) });
    for (const { ws } of list) ws.send(msg);
  }

  private tokenOK(token: string): boolean {
    const want = this.env.DEV_TOKEN;
    if (!want) return false;
    const a = new TextEncoder().encode(token);
    const b = new TextEncoder().encode(want);
    return a.byteLength === b.byteLength && crypto.subtle.timingSafeEqual(a, b);
  }

  private reject(ws: WebSocket, code: string) {
    ws.send(frame({ v: 1, type: "error", code }));
    ws.close(4000, code);
  }
}
