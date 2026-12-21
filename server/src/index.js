// Thejir code server: hands the host a 4-digit code, pairs the joiner who enters
// it, and relays the WebRTC offer/answer/ICE. No game traffic passes through here.
import { DurableObject } from "cloudflare:workers";

const ROOM_LIFETIME_MS = 10 * 60 * 1000;
const MAX_MESSAGE_CHARS = 16 * 1024;
const MAX_MESSAGES_PER_SOCKET = 200;
const CODE_ATTEMPTS = 12;
const RELAYED = new Set(["offer", "answer", "ice"]);

// Browsers always send Origin. Desktop builds send none, so a missing one is allowed.
function originAllowed(origin) {
  if (!origin) return true;
  let host;
  try {
    host = new URL(origin).hostname;
  } catch {
    return false;
  }
  return (
    host === "caseyaward.github.io" ||
    host === "localhost" ||
    host === "127.0.0.1" ||
    /(^|\.)itch\.(io|zone)$/.test(host)
  );
}

function randomCode() {
  return String(crypto.getRandomValues(new Uint32Array(1))[0] % 10000).padStart(4, "0");
}

// A game can't read the HTTP status of a refused WebSocket, so errors are sent
// over an accepted socket that then closes.
function refuse(reason) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  server.send(JSON.stringify({ type: "error", reason }));
  server.close(4000, reason);
  return new Response(null, { status: 101, webSocket: client });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/") return new Response("Thejir code server is running.\n");
    if (url.pathname !== "/host" && url.pathname !== "/join") {
      return new Response("Not found\n", { status: 404 });
    }
    if (!originAllowed(request.headers.get("Origin"))) {
      return new Response("Forbidden\n", { status: 403 });
    }
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return new Response("Expected a WebSocket\n", { status: 426 });
    }

    if (url.pathname === "/join") {
      const code = url.searchParams.get("code") ?? "";
      if (!/^\d{4}$/.test(code)) return refuse("bad_code");
      return env.ROOMS.getByName(code).fetch(request);
    }

    for (let i = 0; i < CODE_ATTEMPTS; i++) {
      const code = randomCode();
      const target = new URL(request.url);
      target.searchParams.set("code", code);
      const response = await env.ROOMS.getByName(code).fetch(new Request(target, request));
      if (response.status !== 409) return response;
    }
    return refuse("server_full");
  },
};

// One Room per code. Socket tags and attachments survive hibernation; fields would not.
export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  peer(role) {
    return this.ctx.getWebSockets(role).find((ws) => ws.readyState === WebSocket.OPEN);
  }

  async fetch(request) {
    const url = new URL(request.url);
    const role = url.pathname === "/host" ? "host" : "join";
    const host = this.peer("host");

    if (role === "host" && host) return new Response("Code in use\n", { status: 409 });
    if (role === "join" && !host) return refuse("no_such_game");
    if (role === "join" && this.peer("join")) return refuse("game_full");

    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, [role]);
    server.serializeAttachment({ role, count: 0 });

    if (role === "host") {
      server.send(JSON.stringify({ type: "hosted", code: url.searchParams.get("code") }));
      await this.ctx.storage.setAlarm(Date.now() + ROOM_LIFETIME_MS);
    } else {
      // The host answers "paired" by creating the WebRTC offer.
      server.send(JSON.stringify({ type: "paired", role: "join" }));
      host.send(JSON.stringify({ type: "paired", role: "host" }));
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  webSocketMessage(ws, message) {
    const state = ws.deserializeAttachment();
    state.count++;
    ws.serializeAttachment(state);
    if (
      typeof message !== "string" ||
      message.length > MAX_MESSAGE_CHARS ||
      state.count > MAX_MESSAGES_PER_SOCKET
    ) {
      ws.close(1008, "limit");
      this.left(state.role);
      return;
    }
    let type;
    try {
      type = JSON.parse(message)?.type;
    } catch {
      return;
    }
    if (RELAYED.has(type)) this.peer(state.role === "host" ? "join" : "host")?.send(message);
  }

  async webSocketClose(ws) {
    this.left(ws.deserializeAttachment().role);
  }

  async webSocketError(ws) {
    this.left(ws.deserializeAttachment().role);
  }

  // The host leaving ends the room. The joiner leaving frees the seat.
  left(role) {
    const other = this.peer(role === "host" ? "join" : "host");
    // A new host may already hold this code; a late close must not touch their room.
    if (this.peer(role)) return;
    other?.send(JSON.stringify({ type: "peer_left" }));
    if (role === "host") other?.close(1000, "host_left");
  }

  async alarm() {
    for (const ws of this.ctx.getWebSockets()) {
      if (ws.readyState !== WebSocket.OPEN) continue;
      ws.send(JSON.stringify({ type: "error", reason: "expired" }));
      ws.close(4000, "expired");
    }
  }
}
