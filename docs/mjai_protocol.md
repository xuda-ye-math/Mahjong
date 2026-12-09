# External AI Interface (MJAI Protocol)

Neon Mahjong Parlor includes a clean, built-in **MJAI** protocol client (`MjaiProtocol` + `MjaiBridge`) so players can connect external Japanese Riichi Mahjong bots (such as **Mortal**, **Akagi**, or custom MJAI bots) directly to 4-player tables without bundling any third-party weights or code.

## Quick Start

1. Start your MJAI bot server locally (HTTP, WebSocket, or TCP NDJSON).
2. Open **Settings → Gameplay** (设置 → 局内辅助).
3. Under **External AI (MJAI)**:
   - Enter the endpoint address (e.g. `http://127.0.0.1:8080/react`, `ws://127.0.0.1:8080`, or `tcp://127.0.0.1:8080`).
   - Click **Test** to verify connectivity.
   - Toggle **MJAI Bot: ON** and choose which AI seats use the external bot (`All AI`, `Toimen`, or `Shimocha`).

If the external bot is unreachable, times out (`5.0s` default), or returns an illegal action, the seat automatically falls back to the built-in AI for that decision so matches never stall.

## Supported Transports

### 1. HTTP / HTTPS (`http://host:port/path`)
The game sends a `POST` request with `Content-Type: application/json`, headers `X-MJAI-Seat` and `X-MJAI-Game-Id`, and JSON body:
```json
{
  "seat": 2,
  "game_id": "nmp_1796825000_1234",
  "can_act": true,
  "events": [
    {"type": "start_game", "id": 2},
    {"type": "start_kyoku", "bakaze": "E", "dora_marker": "3p", "kyoku": 1, "honba": 0, "kyotaku": 0, "oya": 0, "scores": [25000, 25000, 25000, 25000], "tehais": [["?", ...], ["?", ...], ["1m", ...], ["?", ...]]},
    {"type": "tsumo", "actor": 2, "pai": "5mr"}
  ]
}
```
Respond with an MJAI action JSON object (either directly `{"type":"dahai",...}` or wrapped `{"action":{"type":"dahai",...}}`).

### 2. TCP NDJSON (`tcp://host:port` or `host:port`)
Persistent TCP connection exchanging newline-delimited (`\n`) MJAI JSON objects. If the server sends `{"type":"hello",...}`, `MjaiBridge` replies `{"type":"join","name":"NMP_Seat_<n>","room":"<game_id>"}`. Each sent event expects one JSON line reply (typically `{"type":"none"}` for passive events or an action when it is the bot's decision turn).

### 3. WebSocket (`ws://host:port/path` or `wss://...`)
Persistent WebSocket text-frame connection using the same per-event JSON message flow as TCP NDJSON.

## Tile Notation & Information Hiding

- Suits: `1m`–`9m`, `1p`–`9p`, `1s`–`9s`; Red fives: `5mr`, `5pr`, `5sr`
- Winds: `E`, `S`, `W`, `N`
- Dragons: `P` (Haku), `F` (Hatsu), `C` (Chun)
- Hidden opponent tiles: `"?"` (opponents' starting hands and draws are strictly masked as `"?"` for each seat session).

## 2-Step Riichi Flow

When the bot returns `{"type":"reach","actor":<seat>}` during its self-action turn, `MjaiBridge` immediately dispatches `{"type":"reach","actor":<seat>}` as a follow-up event and expects the accompanying `{"type":"dahai","actor":<seat>,"pai":"...","tsumogiri":false}` reply before applying the Riichi discard in `MatchEngine`.
