const WebSocket = require('ws');
const assert = require('assert');
process.env.PORT = 8799;
const { wss } = require('./server');
const room = 'a'.repeat(64), other = 'b'.repeat(64);
const open = (id, r = room) => new Promise((res) => {
  const ws = new WebSocket('ws://localhost:8799'); const got = [];
  ws.on('message', (d) => got.push(JSON.parse(d)));
  ws.on('open', () => { ws.send(JSON.stringify({ t: 'hello', room: r, id, name: id, b: id === 'bell' })); res({ ws, got }); });
});
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
(async () => {
  const a = await open('bell'); await wait(100);
  const b = await open('sheep'); await wait(100);
  const stranger = await open('x', other); await wait(100);
  assert.deepStrictEqual(b.got[0].peers.map((p) => p.id), ['bell']);
  assert.strictEqual(a.got.find((m) => m.t === 'peer').id, 'sheep');
  b.ws.send(JSON.stringify({ t: 'pos', lat: 51.5, lon: -0.1, acc: 5 })); await wait(100);
  const p = a.got.filter((m) => m.t === 'peer').pop();
  assert.strictEqual(p.lat, 51.5);
  assert.strictEqual(stranger.got.filter((m) => m.t === 'peer').length, 0, 'rooms must be isolated');
  b.ws.send(JSON.stringify({ t: 'pos', lat: 999, lon: 0 })); await wait(1000);
  assert.strictEqual(a.got.filter((m) => m.t === 'peer').pop().lat, 51.5, 'bad coordinates ignored');
  const late = await open('late'); await wait(100);
  assert.ok(late.got[0].peers.find((x) => x.id === 'sheep').lat === 51.5, 'newcomer gets last position');
  b.ws.close(); await wait(100);
  assert.ok(a.got.some((m) => m.t === 'gone' && m.id === 'sheep'));
  console.log('relay tests passed'); process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
