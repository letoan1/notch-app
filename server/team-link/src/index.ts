import { BLOB_ID, TEAM_ID } from "./protocol";

export { Team } from "./team";
export { Quota } from "./quota";

type Env = { TEAM: DurableObjectNamespace; BLOBS: R2Bucket };

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (url.pathname === "/health") return new Response("ok");

    // File đã mã hoá: GET đọc thẳng R2 (mã file 128-bit ngẫu nhiên, nội dung đã mã hoá đầu cuối);
    // PUT đi qua Durable Object của team để kiểm vé upload.
    const blob = url.pathname.match(/^\/blob\/([^/]+)\/([^/]+)$/);
    if (blob) {
      if (!TEAM_ID.test(blob[1]) || !BLOB_ID.test(blob[2])) return new Response("not found", { status: 404 });
      if (req.method === "GET") {
        const obj = await env.BLOBS.get(`${blob[1]}/${blob[2]}`);
        if (!obj) return new Response("not found", { status: 404 });
        return new Response(obj.body, { headers: { "Content-Type": "application/octet-stream", "Content-Length": String(obj.size) } });
      }
      if (req.method === "PUT") return env.TEAM.get(env.TEAM.idFromName(blob[1])).fetch(req);
      return new Response("method not allowed", { status: 405 });
    }

    // wss://<host>/team/<teamID>
    const m = url.pathname.match(/^\/team\/([^/]+)$/);
    if (!m || !TEAM_ID.test(m[1])) return new Response("not found", { status: 404 });
    if (req.headers.get("Upgrade") !== "websocket") return new Response("expected websocket", { status: 426 });

    const stub = env.TEAM.get(env.TEAM.idFromName(m[1]));
    return stub.fetch(req);
  },
} satisfies ExportedHandler<Env>;
