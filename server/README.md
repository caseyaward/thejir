# Thejir code server

A small Cloudflare Worker that introduces two players so their games can connect
directly over WebRTC. No game traffic goes through it. It fits the Workers Free plan.

Live at `wss://thejir-signaling.thejir.workers.dev`.

## Protocol

JSON over a WebSocket. Send the plain text `ping` to get `pong`.

| Connect to | Then |
|---|---|
| `/host` | Server sends `{"type":"hosted","code":"0427"}` |
| `/join?code=0427` | Both sides get `{"type":"paired","role":"host"}` or `"join"` |

After `paired`, the host sends an `offer`, the joiner replies with an `answer`, and
both send `ice`. The server passes those three types through unchanged and drops
any other type. Close the socket once WebRTC is connected.

The server can also send `{"type":"peer_left"}` and `{"type":"error","reason":...}`
with `bad_code`, `no_such_game`, `game_full`, `server_full` or `expired`. A code
lasts 10 minutes, or until the host disconnects.

Browsers may only connect from itch.io, the GitHub Pages site and localhost. The
list is in `originAllowed` in `src/index.js`.

## Commands

    npm install
    npm test          # runs the Worker locally and plays both sides
    SERVER_URL=wss://thejir-signaling.thejir.workers.dev npm test   # tests the live server
    npm run deploy
