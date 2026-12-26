// Herd Instinct relay: shares live positions inside a herd "room".
// Protocol v2 is end-to-end encrypted: phones seal names, roles and positions with a key derived
// from the herd code, so this server only relays opaque blobs. It still sees which random member
// ids connect to which room hash, when they send, and their network addresses.
// Everything is held in memory and forgotten when people leave. Run it behind TLS (wss://).
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8787;
const MAX_ROOM = 50;
const POS_TTL_MS = 10 * 60 * 1000;
const MIN_POS_GAP_MS = 900; // per-client rate limit
const MIN_CALL_GAP_MS = 400; // safety calls (SOS, Baa, roll call) are forwarded, never stored
const SEALED = /^[A-Za-z0-9+/=]{20,700}$/;

const rooms = new Map(); // room -> Map(id -> client)

function send(ws, obj) {
  if (ws.readyState === 1) ws.send(JSON.stringify(obj));
}
function view(c) {
  const fresh = c.pos && Date.now() - c.posAt < POS_TTL_MS;
  return { id: c.id, info: c.info, pos: fresh ? c.pos : null };
}
function broadcast(room, exceptId, obj) {
  for (const [id, c] of room) if (id !== exceptId) send(c.ws, obj);
}

const wss = new WebSocketServer({ port: PORT, maxPayload: 2048 });

wss.on('connection', (ws) => {
  let me = null;
  let room = null;
  let lastPosAt = 0;
  let lastCallAt = 0;

  ws.on('message', (raw) => {
    let m;
    try { m = JSON.parse(raw.toString()); } catch { return; }

    if (m.t === 'hello' && !me) {
      if (m.v !== 2 || !/^[0-9a-f]{64}$/.test(m.room || '') || typeof m.id !== 'string' ||
          m.id.length > 32 || !SEALED.test(m.info || '')) {
        return ws.close(1008, 'bad hello');
      }
      room = rooms.get(m.room) || new Map();
      if (room.size >= MAX_ROOM && !room.has(m.id)) return ws.close(1008, 'room full');
      rooms.set(m.room, room);
      room.get(m.id)?.ws.close(1000, 'replaced');
      me = { id: m.id, info: m.info, ws, pos: null, posAt: 0 };
      room.set(me.id, me);
      send(ws, { t: 'peers', peers: [...room.values()].filter((c) => c !== me).map(view) });
      broadcast(room, me.id, { t: 'peer', ...view(me) });
    } else if (m.t === 'call' && me) {
      const now = Date.now();
      if (now - lastCallAt < MIN_CALL_GAP_MS || !SEALED.test(m.ct || '')) return;
      lastCallAt = now;
      broadcast(room, me.id, { t: 'call', id: me.id, ct: m.ct });
    } else if (m.t === 'pos' && me) {
      const now = Date.now();
      if (now - lastPosAt < MIN_POS_GAP_MS) return;
      lastPosAt = now;
      if (!SEALED.test(m.ct || '')) return;
      me.pos = m.ct;
      me.posAt = now;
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
