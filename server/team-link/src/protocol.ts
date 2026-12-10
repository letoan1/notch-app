// Gói tin TeamLink v1 (JSON qua WebSocket). Xem docs/TEAM-LINK.md.
// Server chỉ chuyển gói và kiểm chữ ký; nội dung tin đã mã hoá đầu cuối ở máy khách.

export const VERSION = 1;
export const MAX_FRAME = 64 * 1024;
export const INVITE_TTL = 24 * 3600 * 1000;
/** Tin cho máy offline giữ 7 ngày, tối đa 500 tin mỗi máy. */
export const QUEUE_TTL = 7 * 24 * 3600 * 1000;
export const QUEUE_MAX = 500;
/** File mã hoá tối đa 95 MB (Workers nhận body tối đa 100 MB). */
export const MAX_BLOB = 95 * 1024 * 1024;
export const BLOB_ID = /^[0-9a-f]{32}$/;
/** Số máy nhận tối đa trong một phong bì (cũng là cỡ team tối đa). */
export const MAX_RECIPIENTS = 200;
const RID = /^[A-Za-z0-9]{1,32}$/;

export const TEAM_ID = /^[a-z0-9-]{3,64}$/;
const DEVICE = /^[0-9a-f]{16}$/;
const MSG_ID = /^[A-Za-z0-9_-]{1,64}$/;
const B64 = /^[A-Za-z0-9+/]+={0,2}$/;
const HEX64 = /^[0-9a-f]{64}$/;
const HEX32 = /^[0-9a-f]{32}$/;

/** Bản ghi thành viên, do admin (người tạo team) ký. Người tạo tự ký bản ghi của mình. */
export type Member = {
  device: string; name: string; sign: string; agree: string; by: string; ts: number; sig: string;
};

/** Gỡ thành viên, admin ký. */
export type Removal = { device: string; ts: number; sig: string };

/** Tin đã mã hoá: box = ChaChaPoly(nội dung), keys = khoá tin bọc riêng cho từng máy nhận. */
export type Envelope = {
  id: string; from: string; ts: number; box: string; keys: Record<string, string>; sig: string;
};

export type ClientFrame =
  // invite: bí mật trong mã mời (32 hex); server chỉ lưu SHA-256 của nó.
  | { type: "hello"; device: string; sign: string; sig: string; create?: Member; invite?: string; join?: JoinInfo }
  | { type: "msg"; env: Envelope; transient?: boolean }
  | { type: "invite.create"; hash: string; exp: number }
  | { type: "member.add"; member: Member }
  | { type: "join.deny"; device: string }
  | { type: "member.remove"; removal: Removal }
  | { type: "ack"; id: string }
  | { type: "upload.request"; size: number; rid?: string };

export type JoinInfo = { name: string; agree: string };

export type ServerFrame =
  | { v: 1; type: "challenge"; nonce: string }
  | { v: 1; type: "welcome"; device: string; root: string; transient: true; trial?: number; maxMembers?: number }
  | { v: 1; type: "pending" }
  | { v: 1; type: "members"; members: Member[] }
  | { v: 1; type: "presence"; online: string[] }
  | { v: 1; type: "msg"; env: Envelope }
  | { v: 1; type: "sent"; id: string; delivered: string[]; queued: string[] }
  | { v: 1; type: "upload.ticket"; blob: string; token: string; size: number; rid?: string }
  | { v: 1; type: "join.request"; device: string; name: string; sign: string; agree: string; ts: number }
  | { v: 1; type: "join.closed"; device: string }
  | { v: 1; type: "removed"; removal: Removal }
  | { v: 1; type: "invite.ok"; hash: string }
  | { v: 1; type: "error"; code: string; rid?: string };

// MARK: Chuỗi được ký (phải giống hệt TeamCrypto.swift và scripts/demo-team.mjs)

export const helloText = (team: string, nonce: string) => ["roost-hello-v1", team, nonce].join("\n");

export const memberText = (team: string, m: Omit<Member, "sig">) =>
  ["roost-member-v1", team, m.device, m.name, m.sign, m.agree, m.by, String(m.ts)].join("\n");

export const removalText = (team: string, r: Omit<Removal, "sig">) =>
  ["roost-remove-v1", team, r.device, String(r.ts)].join("\n");

export const envelopeText = (team: string, e: Omit<Envelope, "sig">) =>
  ["roost-msg-v1", team, e.id, e.from, String(e.ts), e.box,
   Object.keys(e.keys).sort().map((d) => `${d}:${e.keys[d]}`).join(",")].join("\n");

// MARK: Kiểm tra gói từ client (không tin gì)

const str = (v: unknown, re: RegExp, max = 4096): v is string => typeof v === "string" && v.length <= max && re.test(v);
const name = (v: unknown): v is string => typeof v === "string" && v.length >= 1 && v.length <= 40 && !/[\n\r]/.test(v);
const int = (v: unknown): v is number => typeof v === "number" && Number.isSafeInteger(v) && v >= 0;

function member(v: any): Member | null {
  if (!v || !str(v.device, DEVICE) || !name(v.name) || !str(v.sign, B64, 64) || !str(v.agree, B64, 64)
      || !str(v.by, DEVICE) || !int(v.ts) || !str(v.sig, B64, 128)) return null;
  return { device: v.device, name: v.name, sign: v.sign, agree: v.agree, by: v.by, ts: v.ts, sig: v.sig };
}

function envelope(v: any): Envelope | null {
  if (!v || !str(v.id, MSG_ID) || !str(v.from, DEVICE) || !int(v.ts) || !str(v.box, B64, 48_000)
      || !str(v.sig, B64, 128) || typeof v.keys !== "object" || v.keys === null) return null;
  const devices = Object.keys(v.keys);
  if (devices.length === 0 || devices.length > MAX_RECIPIENTS) return null;
  if (!devices.every((d) => DEVICE.test(d) && str(v.keys[d], B64, 128))) return null;
  return { id: v.id, from: v.from, ts: v.ts, box: v.box, keys: { ...v.keys }, sig: v.sig };
}

export function parseClient(raw: string | ArrayBuffer): ClientFrame | null {
  if (typeof raw !== "string" || raw.length > MAX_FRAME) return null;
  let f: any;
  try { f = JSON.parse(raw); } catch { return null; }
  if (!f || f.v !== VERSION || typeof f.type !== "string") return null;
  switch (f.type) {
    case "hello": {
      if (!str(f.device, DEVICE) || !str(f.sign, B64, 64) || !str(f.sig, B64, 128)) return null;
      const out: ClientFrame = { type: "hello", device: f.device, sign: f.sign, sig: f.sig };
      if (f.create !== undefined) { const m = member(f.create); if (!m) return null; out.create = m; }
      if (f.invite !== undefined) { if (!str(f.invite, HEX32)) return null; out.invite = f.invite; }
      if (f.join !== undefined) {
        if (!f.join || !name(f.join.name) || !str(f.join.agree, B64, 64)) return null;
        out.join = { name: f.join.name, agree: f.join.agree };
      }
      return out;
    }
    case "msg": { const env = envelope(f.env); return env ? { type: "msg", env, transient: f.transient === true } : null; }
    case "invite.create":
      return str(f.hash, HEX64) && int(f.exp) ? { type: "invite.create", hash: f.hash, exp: f.exp } : null;
    case "member.add": { const m = member(f.member); return m ? { type: "member.add", member: m } : null; }
    case "join.deny": return str(f.device, DEVICE) ? { type: "join.deny", device: f.device } : null;
    case "member.remove": {
      const r = f.removal;
      if (!r || !str(r.device, DEVICE) || !int(r.ts) || !str(r.sig, B64, 128)) return null;
      return { type: "member.remove", removal: { device: r.device, ts: r.ts, sig: r.sig } };
    }
    case "ack": return str(f.id, MSG_ID) ? { type: "ack", id: f.id } : null;
    case "upload.request":
      if (!int(f.size) || f.size <= 0 || f.size > MAX_BLOB) return null;
      if (f.rid !== undefined && !str(f.rid, RID, 32)) return null;
      return { type: "upload.request", size: f.size, rid: f.rid };
    default: return null;
  }
}

export const frame = (f: ServerFrame) => JSON.stringify(f);

// MARK: Mật mã (WebCrypto trong Workers)

export const b64 = {
  decode(s: string): Uint8Array { return Uint8Array.from(atob(s), (c) => c.charCodeAt(0)); },
  encode(b: Uint8Array): string { let s = ""; for (const x of b) s += String.fromCharCode(x); return btoa(s); },
};

/** Mã máy = 16 ký tự hex đầu của SHA-256(khoá ký công khai). */
export async function deviceID(signB64: string): Promise<string> {
  const h = new Uint8Array(await crypto.subtle.digest("SHA-256", b64.decode(signB64)));
  return [...h.slice(0, 8)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

export async function verify(signB64: string, text: string, sigB64: string): Promise<boolean> {
  try {
    const raw = b64.decode(signB64);
    if (raw.byteLength !== 32) return false;
    const key = await crypto.subtle.importKey("raw", raw, { name: "Ed25519" }, false, ["verify"]);
    return await crypto.subtle.verify("Ed25519", key, b64.decode(sigB64), new TextEncoder().encode(text));
  } catch {
    return false;
  }
}

export async function sha256hex(s: string): Promise<string> {
  const h = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)));
  return [...h].map((x) => x.toString(16).padStart(2, "0")).join("");
}
