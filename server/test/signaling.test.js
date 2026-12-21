// Runs the Worker in Cloudflare's local runtime and plays both sides.
// Set SERVER_URL=wss://... to run the same tests against a deployed server.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import WebSocket from "ws";
import { unstable_startWorker } from "wrangler";

let worker, base;
before(async () => {
  if (process.env.SERVER_URL) {
    base = process.env.SERVER_URL.replace(/\/$/, "");
    return;
  }
  worker = await unstable_startWorker({ config: "wrangler.jsonc", dev: { server: { port: 0 }, inspector: false } });
  base = (await worker.url).href.replace(/^http/, "ws").replace(/\/$/, "");
});
after(() => worker?.dispose());

function connect(path, options = {}) {
  const ws = new WebSocket(base + path, options);
  const queue = [], waiting = [];
  ws.on("message", (d) => {
    const text = d.toString();
    const m = text === "pong" ? text : JSON.parse(text);
    waiting.length ? waiting.shift()(m) : queue.push(m);
  });
  const closed = new Promise((r) => ws.on("close", (code) => r(code)));
  const failed = new Promise((r) => ws.on("error", r));
  const next = () =>
    queue.length ? Promise.resolve(queue.shift()) : new Promise((resolve, reject) => {
      const t = setTimeout(() => reject(new Error("no message on " + path)), 5000);
      waiting.push((m) => { clearTimeout(t); resolve(m); });
    });
  return { ws, next, closed, failed, queue, send: (m) => ws.send(typeof m === "string" ? m : JSON.stringify(m)) };
}

async function pair() {
  const host = connect("/host");
  const { type, code } = await host.next();
  assert.equal(type, "hosted");
  assert.match(code, /^\d{4}$/);
  const join = connect("/join?code=" + code);
  assert.deepEqual(await join.next(), { type: "paired", role: "join" });
  assert.deepEqual(await host.next(), { type: "paired", role: "host" });
  return { host, join, code };
}

test("relays offer, answer and ICE between the pair", async () => {
  const { host, join } = await pair();
  const offer = { type: "offer", sdp: "v=0 host" }, answer = { type: "answer", sdp: "v=0 join" };
  const ice = { type: "ice", media: "0", index: 0, name: "candidate:1" };
  host.send(offer);
  assert.deepEqual(await join.next(), offer);
  join.send(answer);
  assert.deepEqual(await host.next(), answer);
  host.send(ice);
  assert.deepEqual(await join.next(), ice);
  host.ws.close();
});

test("wrong, malformed and full codes give a readable reason", async () => {
  const bad = connect("/join?code=12");
  assert.equal((await bad.next()).reason, "bad_code");
  const { host, code } = await pair();
  const third = connect("/join?code=" + code);
  assert.equal((await third.next()).reason, "game_full");
  const none = connect("/join?code=" + (code === "0000" ? "0001" : "0000"));
  assert.equal((await none.next()).reason, "no_such_game");
  host.ws.close();
});

test("joiner leaving frees the seat; host leaving ends the game", async () => {
  const { host, join, code } = await pair();
  join.ws.close();
  assert.equal((await host.next()).type, "peer_left");
  const again = connect("/join?code=" + code);
  assert.equal((await again.next()).type, "paired");
  assert.equal((await host.next()).type, "paired");
  host.ws.close();
  assert.equal((await again.next()).type, "peer_left");
  await again.closed;
  const late = connect("/join?code=" + code);
  assert.equal((await late.next()).reason, "no_such_game");
});

test("unknown message types are dropped and oversized ones disconnect", async () => {
  const { host, join } = await pair();
  host.send({ type: "hosted", code: "9999" });
  host.send("not json");
  host.send("ping");
  assert.equal(await host.next(), "pong");
  host.send({ type: "ice", n: 1 });
  assert.equal((await join.next()).n, 1);
  host.send({ type: "offer", sdp: "x".repeat(20000) });
  assert.equal((await join.next()).type, "peer_left");
  assert.equal(await host.closed, 1008);
});

test("relays a match past the introduction's message limit", async () => {
  const { host, join } = await pair();
  join.send({ type: "relay" });
  assert.equal((await host.next()).type, "relay");
  host.send({ type: "relay" });
  assert.equal((await join.next()).type, "relay");
  host.send({ type: "check" });        // the joiner is here, so this gets no answer
  for (let n = 0; n < 300; n++) {
    const [from, to] = n % 2 ? [host, join] : [join, host];
    const move = { type: "game", m: { t: "act", n } };
    from.send(move);
    assert.deepEqual(await to.next(), move);
  }
  join.ws.close();
  assert.equal((await host.next()).type, "peer_left");
  host.ws.close();
});

test("only the game's own sites may connect from a browser", async () => {
  const evil = connect("/host", { origin: "https://evil-itch.io" });
  assert.match((await evil.failed).message, /403/);
  for (const origin of ["https://html-classic.itch.zone", "https://caseyaward.github.io"]) {
    const ok = connect("/host", { origin });
    assert.equal((await ok.next()).type, "hosted");
    ok.ws.close();
  }
});
