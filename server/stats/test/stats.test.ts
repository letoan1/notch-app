import { env } from "cloudflare:workers";
import { SELF } from "cloudflare:test";
import { beforeAll, describe, expect, it } from "vitest";
import schema from "../migrations/0001_init.sql?raw";

const { DB } = env as { DB: D1Database };
const worker = SELF;

const good = {
  v: 1, install: "0b6f3c1e-8a2d-4c5e-9f10-1234567890ab", first: "2026-12-01", ver: "1.7.0", os: "26.1",
  arch: "arm64", lang: "vi", theme: "cassette", features: ["claude_hook", "lyrics", "lyrics"],
  counts: { notch_open: 12, permission: 3 }, crashes: 0, unclean: 1,
};
const post = (body: unknown, path = "/v1/ping") =>
  worker.fetch(new Request("https://stats.test" + path, { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body) }));

beforeAll(async () => {
  for (const sql of schema.split(";").map((s) => s.trim()).filter(Boolean)) await DB.prepare(sql).run();
});

describe("ping", () => {
  it("stores one row per install per day and overwrites a resend", async () => {
    expect((await post(good)).status).toBe(204);
    expect((await post({ ...good, counts: { notch_open: 20 } })).status).toBe(204);
    const rows = await DB.prepare("SELECT * FROM pings WHERE install = ?").bind(good.install).all();
    expect(rows.results.length).toBe(1);
    const r = rows.results[0] as Record<string, unknown>;
    expect(r.counts).toBe('{"notch_open":20}');
    expect(r.features).toBe('["claude_hook","lyrics"]');
    expect(r.day).toBe(new Date().toISOString().slice(0, 10));
  });

  it("updates only the version on the same install and UTC day, even on retries", async () => {
    const install = crypto.randomUUID();
    const update = { v: 1, kind: "version", install, ver: "1.8.0" };
    const read = async () => (await DB.prepare("SELECT * FROM pings WHERE install = ?").bind(install).all()).results;
    expect((await post({ ...good, install, crashes: 2 })).status).toBe(204);
    const [before] = await read();
    for (const ver of ["1.8.0", "1.8.0", "1.8.1"]) {
      expect((await post({ ...update, ver })).status).toBe(204);
      expect(await read()).toEqual([{ ...before, ver }]);
    }
    await DB.prepare("UPDATE pings SET day = '2000-01-01' WHERE install = ?").bind(install).run();
    expect((await post(update)).status).toBe(409);
    expect(await read()).toEqual([{ ...before, day: "2000-01-01", ver: "1.8.1" }]);
  });

  it("rejects malformed version updates without inserting a machine", async () => {
    const update = { v: 1, kind: "version", install: crypto.randomUUID(), ver: "1.8.0" };
    for (const bad of [{ v: 2 }, { install: "bad" }, { ver: "" }, { ver: "a".repeat(25) }, { counts: {} }]) {
      expect((await post({ ...update, ...bad })).status).toBe(400);
    }
    expect((await post(update)).status).toBe(409);
    expect(await DB.prepare("SELECT 1 FROM pings WHERE install = ?").bind(update.install).first()).toBeNull();
  });

  it("rejects malformed pings", async () => {
    for (const bad of [
      { ...good, v: 2 }, { ...good, install: "me@example.com" }, { ...good, arch: "ppc" },
      { ...good, features: ["Hello World"] }, { ...good, counts: { x: -1 } }, { ...good, crashes: 1.5 },
      { ...good, theme: "x".repeat(40) }, [good],
    ]) expect((await post(bad)).status).toBe(400);
    expect((await post("{not json")).status).toBe(400);
    expect((await post("x".repeat(5000))).status).toBe(413);
  });

  it("only answers POST /v1/ping and /health", async () => {
    expect((await post(good, "/v2/ping")).status).toBe(404);
    expect((await worker.fetch(new Request("https://stats.test/v1/ping"))).status).toBe(405);
    expect((await worker.fetch(new Request("https://stats.test/health"))).status).toBe(200);
  });
});
