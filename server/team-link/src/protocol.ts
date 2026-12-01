// Gói tin TeamLink v1 (JSON qua WebSocket). Bước 1: chưa mã hoá, chưa ký, xác thực bằng DEV_TOKEN.

export const VERSION = 1;
export const MAX_FRAME = 64 * 1024;

export type Peer = { device: string; name: string };

export type ClientFrame =
  | { v: 1; type: "hello"; device: string; name: string; token: string }
  | { v: 1; type: "msg"; id: string; to?: string[]; body: unknown };

export type ServerFrame =
  | { v: 1; type: "challenge"; nonce: string }
  | { v: 1; type: "welcome"; device: string }
  | { v: 1; type: "presence"; peers: Peer[] }
  | { v: 1; type: "msg"; id: string; from: string; ts: number; body: unknown }
  | { v: 1; type: "sent"; id: string; delivered: string[] }
  | { v: 1; type: "error"; code: string };

const ID = /^[A-Za-z0-9_-]{1,64}$/;
export const TEAM_ID = /^[a-z0-9-]{3,64}$/;

/** Trả về gói hợp lệ hoặc null. Không tin gì từ client. */
export function parseClient(raw: string | ArrayBuffer): ClientFrame | null {
  if (typeof raw !== "string" || raw.length > MAX_FRAME) return null;
  let f: any;
  try { f = JSON.parse(raw); } catch { return null; }
  if (!f || f.v !== VERSION || typeof f.type !== "string") return null;
  switch (f.type) {
    case "hello":
      if (!ID.test(f.device) || typeof f.token !== "string") return null;
      if (typeof f.name !== "string" || f.name.length === 0 || f.name.length > 40) return null;
      return { v: 1, type: "hello", device: f.device, name: f.name, token: f.token };
    case "msg":
      if (!ID.test(f.id) || !("body" in f)) return null;
      if (f.to !== undefined) {
        if (!Array.isArray(f.to) || f.to.length === 0 || f.to.length > 50) return null;
        if (!f.to.every((d: unknown) => typeof d === "string" && ID.test(d))) return null;
      }
      return { v: 1, type: "msg", id: f.id, to: f.to, body: f.body };
    default:
      return null;
  }
}

export const frame = (f: ServerFrame) => JSON.stringify(f);
