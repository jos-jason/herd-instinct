# Herd Instinct relay (optional)

A tiny WebSocket server that lets herd members share **live positions over the internet**.
The app works without it: with "Live locations" off, everything runs on Bluetooth alone.

- Rooms are a SHA-256 of the herd code, so the server never learns the code.
- Memory only: no accounts, no database, positions expire after 10 minutes and vanish when people leave.
- Limits: 50 members per room, 1 position per second per client, 2 KB messages.
- **Whoever runs the server can see positions while they are shared.** Run your own, behind TLS.

```bash
cd server
npm install
npm test        # protocol tests
npm start       # listens on :8787 (set PORT to change)
```

Put it behind a TLS proxy (Caddy, nginx, Cloudflare Tunnel) so phones can use `wss://your-host`.
Android blocks plain `ws://` to remote hosts, so use `wss://` outside local testing.

## Protocol

| Direction | Message |
|---|---|
| phone → server | `{"t":"hello","room":"<64 hex>","id":"<member id>","name":"Maya","b":1}` |
| phone → server | `{"t":"pos","lat":51.5,"lon":-0.1,"acc":6}` |
| server → phone | `{"t":"peers","peers":[{id,name,b,lat,lon,acc,ts}]}` when you join |
| server → phone | `{"t":"peer",id,name,b,lat,lon,acc,ts}` when someone joins or moves |
| server → phone | `{"t":"gone","id":"..."}` when someone leaves |
