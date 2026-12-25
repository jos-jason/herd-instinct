// Herd Instinct relay: shares live positions inside a herd "room".
// Rooms are keyed by a SHA-256 of the herd code, so the server never sees the code itself.
// Everything is held in memory and forgotten when people leave. Run it behind TLS (wss://).
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8787;
const MAX_ROOM = 50;
const POS_TTL_MS = 10 * 60 * 1000;
const MIN_POS_GAP_MS = 900; // per-client rate limit

const rooms = new Map(); // room -> Map(id -> client)

function send(ws, obj) {
  if (ws.readyState === 1) ws.send(JSON.stringify(obj));
}
function view(c) {
  const fresh = c.pos && Date.now() - c.pos.ts < POS_TTL_MS;
  return { id: c.id, name: c.name, b: c.b, ...(fresh ? c.pos : {}) };
}
function broadcast(room, exceptId, obj) {
  for (const [id, c] of room) if (id !== exceptId) send(c.ws, obj);
}

const wss = new WebSocketServer({ port: PORT, maxPayload: 2048 });

wss.on('connection', (ws) => {
  let me = null;
  let room = null;
  let lastPosAt = 0;

  ws.on('message', (raw) => {
    let m;
    try { m = JSON.parse(raw.toString()); } catch { return; }

    if (m.t === 'hello' && !me) {
      if (!/^[0-9a-f]{64}$/.test(m.room || '') || typeof m.id !== 'string' || m.id.length > 32) {
        return ws.close(1008, 'bad hello');
      }
      room = rooms.get(m.room) || new Map();
      if (room.size >= MAX_ROOM && !room.has(m.id)) return ws.close(1008, 'room full');
      rooms.set(m.room, room);
      room.get(m.id)?.ws.close(1000, 'replaced');
      me = { id: m.id, name: String(m.name || '').slice(0, 40), b: m.b ? 1 : 0, ws, pos: null };
      room.set(me.id, me);
      send(ws, { t: 'peers', peers: [...room.values()].filter((c) => c !== me).map(view) });
      broadcast(room, me.id, { t: 'peer', ...view(me) });
    } else if (m.t === 'pos' && me) {
      const now = Date.now();
      if (now - lastPosAt < MIN_POS_GAP_MS) return;
      lastPosAt = now;
      const { lat, lon, acc } = m;
      if (![lat, lon].every(Number.isFinite) || Math.abs(lat) > 90 || Math.abs(lon) > 180) return;
      me.pos = { lat, lon, acc: Number.isFinite(acc) ? acc : null, ts: now };
      broadcast(room, me.id, { t: 'peer', ...view(me) });
    }
  });

  ws.on('close', () => {
    if (!me || !room) return;
    if (room.get(me.id) === me) {
      room.delete(me.id);
      broadcast(room, me.id, { t: 'gone', id: me.id });
      if (room.size === 0) for (const [k, v] of rooms) if (v === room) rooms.delete(k);
    }
  });
  ws.on('error', () => {});
});

console.log(`Herd Instinct relay listening on :${PORT}`);
module.exports = { wss };
