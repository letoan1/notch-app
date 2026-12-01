import { TEAM_ID } from "./protocol";

export { Team } from "./team";

type Env = { TEAM: DurableObjectNamespace; DEV_TOKEN?: string };

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (url.pathname === "/health") return new Response("ok");

    // wss://<host>/team/<teamID>
    const m = url.pathname.match(/^\/team\/([^/]+)$/);
    if (!m || !TEAM_ID.test(m[1])) return new Response("not found", { status: 404 });
    if (req.headers.get("Upgrade") !== "websocket") return new Response("expected websocket", { status: 426 });

    const stub = env.TEAM.get(env.TEAM.idFromName(m[1]));
    return stub.fetch(req);
  },
} satisfies ExportedHandler<Env>;
