// Nhận ping ẩn danh của Roost: POST /v1/ping, JSON nhỏ, trả 204. Không lưu IP hay header nào.
// Trường nào sai kiểu thì bỏ cả ping (400), để bảng chỉ có dữ liệu sạch.

type Env = { DB: D1Database };

export type Ping = {
  install: string; first: string; ver: string; os: string; arch: string; lang: string; theme: string;
  features: string[]; counts: Record<string, number>; crashes: number; unclean: number;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const VER = /^[0-9A-Za-z.+-]{1,24}$/;
const NAME = /^[a-z][a-z0-9_.]{0,31}$/;
const MAX_BODY = 4096;
const MAX_KEYS = 48;

const int = (v: unknown, max: number): v is number => Number.isInteger(v) && (v as number) >= 0 && (v as number) <= max;
const str = (v: unknown, re: RegExp): v is string => typeof v === "string" && re.test(v);

export function parsePing(raw: unknown): Ping | null {
  if (typeof raw !== "object" || raw === null || Array.isArray(raw)) return null;
  const p = raw as Record<string, unknown>;
  if (p.v !== 1) return null;
  if (!str(p.install, UUID) || !str(p.first, DAY) || !str(p.ver, VER) || !str(p.os, VER)) return null;
  if (p.arch !== "arm64" && p.arch !== "x86_64") return null;
  if (!str(p.lang, NAME) || !str(p.theme, NAME)) return null;
  if (!Array.isArray(p.features) || p.features.length > MAX_KEYS || !p.features.every((f) => str(f, NAME))) return null;
  if (typeof p.counts !== "object" || p.counts === null || Array.isArray(p.counts)) return null;
  const counts = Object.entries(p.counts as Record<string, unknown>);
  if (counts.length > MAX_KEYS || !counts.every(([k, n]) => NAME.test(k) && int(n, 1_000_000))) return null;
  if (!int(p.crashes, 1000) || !int(p.unclean, 1000)) return null;
  return {
    install: p.install, first: p.first, ver: p.ver, os: p.os, arch: p.arch, lang: p.lang, theme: p.theme,
    features: [...new Set(p.features as string[])].sort(), counts: Object.fromEntries(counts) as Record<string, number>,
    crashes: p.crashes, unclean: p.unclean,
  };
}

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (url.pathname === "/health") return new Response("ok");
    if (url.pathname !== "/v1/ping") return new Response("not found", { status: 404 });
    if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
    const length = Number(req.headers.get("Content-Length") ?? "0");
    if (length > MAX_BODY) return new Response("too large", { status: 413 });
    const text = await req.text();
    if (text.length > MAX_BODY) return new Response("too large", { status: 413 });
    let body: unknown;
    try { body = JSON.parse(text); } catch { return new Response("bad json", { status: 400 }); }
    const day = new Date().toISOString().slice(0, 10);
    // Bản mới mở sau ping trong ngày. Không tạo dòng hoặc ghi đè bộ đếm đã nhận.
    if (body && typeof body === "object" && "kind" in body) {
      const p = body as Record<string, unknown>;
      if (p.kind !== "version" || p.v !== 1 || !str(p.install, UUID) || !str(p.ver, VER) || Object.keys(p).length !== 4) {
        return new Response("bad version update", { status: 400 });
      }
      const result = await env.DB.prepare("UPDATE pings SET ver = ? WHERE day = ? AND install = ?")
        .bind(p.ver, day, p.install).run();
      return new Response(null, { status: result.meta.changes ? 204 : 409 });
    }
    const p = parsePing(body);
    if (!p) return new Response("bad ping", { status: 400 });
    await env.DB.prepare(
      `INSERT INTO pings (day, install, first, ver, os, arch, lang, theme, features, counts, crashes, unclean)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12)
       ON CONFLICT (day, install) DO UPDATE SET first = ?3, ver = ?4, os = ?5, arch = ?6, lang = ?7, theme = ?8,
         features = ?9, counts = ?10, crashes = ?11, unclean = ?12`,
    ).bind(day, p.install, p.first, p.ver, p.os, p.arch, p.lang, p.theme,
      JSON.stringify(p.features), JSON.stringify(p.counts), p.crashes, p.unclean).run();
    return new Response(null, { status: 204 });
  },
} satisfies ExportedHandler<Env>;
