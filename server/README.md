# Herd Instinct relay (optional)

A tiny WebSocket server that lets herd members share **live positions over the internet**.
The app works without it: with "Live locations" off, everything runs on Bluetooth alone.

- **End-to-end encrypted (protocol v2).** Phones seal names, roles and positions with AES-256-GCM using a key
  derived from the herd code (PBKDF2, 60,000 rounds). The server only relays opaque blobs and never sees the code,
  names or coordinates. The room id is derived from the same slow derivation, so each code guess costs a full derivation.
- It can still see which random member ids are in which room, when they send, and their network addresses.
- Privacy is **only as strong as the herd code**. Use the app's dice button to generate a strong one; a short word can be guessed.
- Memory only: no accounts, no database, positions expire after 10 minutes and vanish when people leave.
- Limits: 50 members per room, 1 position per second per client, small sealed messages only.

```bash
cd server
npm install
npm test        # protocol tests
npm start       # listens on :8787 (set PORT to change)
```

Put it behind a TLS proxy (Caddy, nginx, Cloudflare Tunnel) so phones can use `wss://your-host`.
Android blocks plain `ws://` to remote hosts, so use `wss://` outside local testing.

## Protocol (v2)

| Direction | Message |
|---|---|
| phone → server | `{"t":"hello","v":2,"room":"<64 hex>","id":"<member id>","info":"<sealed {n,b}>"}` |
| phone → server | `{"t":"pos","ct":"<sealed {lat,lon,acc,ts}>"}` |
| server → phone | `{"t":"peers","peers":[{id,info,pos}]}` when you join |
| server → phone | `{"t":"peer",id,info,pos}` when someone joins or moves |
| phone → server | `{"t":"call","ct":"<sealed safety call>"}` (SOS, Baa, roll call; 1 per 0.4 s) |
| server → phone | `{"t":"call","id":"<sender conn>","ct":"..."}` forwarded to everyone else in the room, never stored |
| server → phone | `{"t":"gone","id":"..."}` when someone leaves |

Sealed = base64(nonce 12 B + ciphertext + tag 16 B). Phones drop positions older than 10 minutes or more than
2 minutes in the future, so replayed old messages can't move anyone. Version-1 (plaintext) clients are refused.

Check client and server together: start a relay on :8801 and run `dart run --enable-asserts tool/relay_e2e.dart`.
