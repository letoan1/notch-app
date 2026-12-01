import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";

type Frame = { type: string; [k: string]: any };

/** Mở WebSocket tới team, gom các gói nhận được. */
async function connect(team = "team-a") {
  const res = await SELF.fetch(`https://relay.test/team/${team}`, { headers: { Upgrade: "websocket" } });
  expect(res.status).toBe(101);
  const ws = res.webSocket!;
  const inbox: Frame[] = [];
  const waiters: (() => void)[] = [];
  let closed: number | null = null;
  ws.addEventListener("message", (e) => {
    inbox.push(JSON.parse(e.data as string));
    waiters.splice(0).forEach((w) => w());
  });
  ws.addEventListener("close", (e) => {
    closed = e.code;
    waiters.splice(0).forEach((w) => w());
  });
  ws.accept();

  /** Chờ gói đầu tiên khớp điều kiện (lấy ra khỏi inbox). */
  async function next(type: string, match: (f: Frame) => boolean = () => true): Promise<Frame> {
    for (let i = 0; i < 50; i++) {
      const at = inbox.findIndex((f) => f.type === type && match(f));
      if (at >= 0) return inbox.splice(at, 1)[0];
      await new Promise<void>((r) => { waiters.push(r); setTimeout(r, 40); });
    }
    throw new Error(`timeout waiting for ${type}; got ${JSON.stringify(inbox)}`);
  }
  const send = (f: object) => ws.send(JSON.stringify({ v: 1, ...f }));
  async function waitClosed() {
    for (let i = 0; i < 50 && closed === null; i++) await new Promise<void>((r) => { waiters.push(r); setTimeout(r, 40); });
    return closed;
  }
  return { ws, inbox, next, send, waitClosed };
}

async function join(device: string, team = "team-a") {
  const c = await connect(team);
  await c.next("challenge");
  c.send({ type: "hello", device, name: device.toUpperCase(), token: "test-token" });
  await c.next("welcome");
  return c;
}

describe("route", () => {
  it("404 cho team id sai", async () => {
    const res = await SELF.fetch("https://relay.test/team/BAD_ID!", { headers: { Upgrade: "websocket" } });
    expect(res.status).toBe(404);
  });
  it("426 khi không phải websocket", async () => {
    const res = await SELF.fetch("https://relay.test/team/team-a");
    expect(res.status).toBe(426);
  });
});

describe("hello", () => {
  it("token sai thì bị đóng", async () => {
    const c = await connect();
    await c.next("challenge");
    c.send({ type: "hello", device: "mac1", name: "Mac", token: "nope" });
    expect((await c.next("error")).code).toBe("unauthorized");
    expect(await c.waitClosed()).toBe(4000);
  });

  it("gửi msg trước hello thì bị đóng", async () => {
    const c = await connect();
    await c.next("challenge");
    c.send({ type: "msg", id: "m1", body: "hi" });
    expect((await c.next("error")).code).toBe("unauthorized");
  });

  it("gói rác thì bị đóng", async () => {
    const c = await connect();
    await c.next("challenge");
    c.ws.send("{not json");
    expect((await c.next("error")).code).toBe("bad_frame");
  });
});

describe("presence", () => {
  it("báo cho cả team khi có máy vào và ra", async () => {
    const a = await join("mac-a", "team-p");
    const b = await join("mac-b", "team-p");
    const both = await a.next("presence", (f) => f.peers.length === 2);
    expect(both.peers.map((p: any) => p.device).sort()).toEqual(["mac-a", "mac-b"]);

    b.ws.close(1000, "bye");
    const one = await a.next("presence", (f) => f.peers.length === 1);
    expect(one.peers[0].device).toBe("mac-a");
  });

  it("cùng device nối lại thì kết nối cũ bị đóng", async () => {
    const old = await join("mac-a", "team-r");
    await join("mac-a", "team-r");
    expect(await old.waitClosed()).toBe(4001);
  });
});

describe("msg", () => {
  it("không có to: tới cả team trừ người gửi", async () => {
    const a = await join("a", "team-m1");
    const b = await join("b", "team-m1");
    const c = await join("c", "team-m1");
    a.send({ type: "msg", id: "m1", body: { text: "chào" } });
    const sent = await a.next("sent");
    expect(sent.delivered.sort()).toEqual(["b", "c"]);
    for (const peer of [b, c]) {
      const got = await peer.next("msg");
      expect(got).toMatchObject({ id: "m1", from: "a", body: { text: "chào" } });
      expect(typeof got.ts).toBe("number");
    }
    expect(a.inbox.some((f) => f.type === "msg")).toBe(false);
  });

  it("có to: chỉ tới đúng người", async () => {
    const a = await join("a", "team-m2");
    const b = await join("b", "team-m2");
    const c = await join("c", "team-m2");
    a.send({ type: "msg", id: "m2", to: ["c"], body: "riêng" });
    expect((await a.next("sent")).delivered).toEqual(["c"]);
    expect((await c.next("msg")).body).toBe("riêng");
    await new Promise((r) => setTimeout(r, 100));
    expect(b.inbox.some((f) => f.type === "msg")).toBe(false);
  });

  it("team khác không nhận được", async () => {
    const a = await join("a", "team-x1");
    const other = await join("b", "team-x2");
    a.send({ type: "msg", id: "m3", body: "x" });
    expect((await a.next("sent")).delivered).toEqual([]);
    await new Promise((r) => setTimeout(r, 100));
    expect(other.inbox.some((f) => f.type === "msg")).toBe(false);
  });
});
