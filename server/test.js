const WebSocket = require('ws');
const assert = require('assert');
process.env.PORT = 8799;
const { wss } = require('./server');
const room = 'a'.repeat(64), other = 'b'.repeat(64);
const blob = (c) => Buffer.from(c.repeat(30)).toString('base64'); // stands in for sealed data
const open = (id, r = room) => new Promise((res) => {
  const ws = new WebSocket('ws://localhost:8799'); const got = [];
  ws.on('message', (d) => got.push(JSON.parse(d)));
  ws.on('close', (code) => { got.closedWith = code; });
  ws.on('open', () => { ws.send(JSON.stringify({ t: 'hello', v: 2, room: r, id, info: blob(id) })); res({ ws, got }); });
});
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
(async () => {
  const a = await open('bell'); await wait(100);
  const b = await open('sheep'); await wait(100);
  const stranger = await open('x', other); await wait(100);
  assert.deepStrictEqual(b.got[0].peers.map((p) => p.id), ['bell']);
  assert.strictEqual(b.got[0].peers[0].info, blob('bell'));
  assert.strictEqual(a.got.find((m) => m.t === 'peer').id, 'sheep');
  b.ws.send(JSON.stringify({ t: 'pos', ct: blob('p1') })); await wait(100);
  assert.strictEqual(a.got.filter((m) => m.t === 'peer').pop().pos, blob('p1'));
  assert.strictEqual(stranger.got.filter((m) => m.t === 'peer').length, 0, 'rooms must be isolated');
  b.ws.send(JSON.stringify({ t: 'pos', ct: blob('p2') })); await wait(1000);
  assert.strictEqual(a.got.filter((m) => m.t === 'peer').pop().pos, blob('p1'), 'rate limit drops rapid updates');
  b.ws.send(JSON.stringify({ t: 'pos', ct: '<script>' })); await wait(1000);
  assert.strictEqual(a.got.filter((m) => m.t === 'peer').pop().pos, blob('p1'), 'non-sealed data ignored');
  const late = await open('late'); await wait(100);
  assert.strictEqual(late.got[0].peers.find((x) => x.id === 'sheep').pos, blob('p1'), 'newcomer gets last sealed position');
  const old = new WebSocket('ws://localhost:8799'); let oldClosed = null;
  old.on('close', (c) => { oldClosed = c; });
  old.on('open', () => old.send(JSON.stringify({ t: 'hello', room, id: 'v1', name: 'x', b: 0 })));
  await wait(200); assert.strictEqual(oldClosed, 1008, 'old plaintext clients are refused');
  b.ws.close(); await wait(100);
  assert.ok(a.got.some((m) => m.t === 'gone' && m.id === 'sheep'));
  console.log('relay tests passed'); process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
