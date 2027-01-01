# Herd Instinct plan

Step 1 (built): join a herd by code; phone advertises + scans a code-derived BLE service UUID;
if the herd was heard and then nothing for 25 s, the phone buzzes (repeat every 10 s) and shows
an arrow to where the herd was last heard (GPS + compass).

Known limits of step 1
- The arrow points at the spot where you last heard the herd, not where they are now (BLE cannot
  share positions once out of range). Real-time herd location needs a small relay server (step 3).
- Phones must keep the app running. Android needs a foreground service and iOS background BLE
  needs testing for reliable buzzing with the screen off (step 2).
- Members are counted by BLE address; iOS rotates these, so counts can be off by a little.

Step 2 (built, untested on devices): Android runs a location foreground service (notification
"Keeping an eye on your herd", wake lock) so Bluetooth and buzzing continue with the screen off;
iOS uses background location + bluetooth-central/peripheral modes; the last herd is rejoined on
launch; scan restarts every 5 min and when Bluetooth comes back on. Icon: three sheep (tool_icon.py).
Known: iPhones advertising in the background use Apple's overflow area, which only other iPhones can
see, so Android may miss a backgrounded iPhone. If testing shows this, add a tiny relay server.

Step 3 (built, untested on devices): every phone hosts a tiny read-only Bluetooth service with its
id, name and role. A phone that hears an unknown herd mate connects once, reads it, and from then
on tracks that member by id (addresses rotate, ids do not). Bellwether = a switch at join. The
Bellwether's phone buzzes (and shows a banner) when a known member is out of range 25 s; "Got it"
silences that member until they are heard again. Everyone gets a member list with per-member arrows
toward where that member was last heard. One-phone test: the test button adds a pretend member.
Limits: only members I hear directly are listed (no relaying through other phones); the arrow is
still "last heard" not live.

Next
3. Bellwether role, member list, straying member alert, optional position relay.
4. Bellwether map navigation (open Apple/Google Maps to the strayed member).

Step 5 (built, untested on devices): gossip. Each phone serves a second readable Bluetooth value
listing up to ~8 sightings (id, short name, age in seconds, rounded position, hops). Every 45 s
(15 s in alert) a phone connects briefly to the neighbour it has asked least recently, reads that
list, and keeps anything newer than what it knows. News is passed on up to 3 hops and dropped after
5 minutes. Effect: "missing" is judged on the freshest of direct hearing or gossip; arrows use the
freshest of live relay position, gossip, or my own last-heard spot.
Limits: a phone that hears nobody cannot receive gossip (nothing to connect to), so the person who
strayed still relies on the arrow to the last-heard spot; positions are rounded to ~1 m and the
reporter's position stands in for the sighted person's.

Step 6 (built, untested on devices): relay v2 is end-to-end encrypted. Key and room id both come from
PBKDF2(herd code, 60k rounds); positions, names and roles are AES-256-GCM sealed; the server relays blobs.
Verified: unit tests (round trip, wrong herd, tamper, replay window), node protocol tests, and the Dart
client talking to the real server. Limit: a guessable code is guessable; the join screen warns and offers
a generator. Idea: QR carries a random key so no typed code is needed.
Next (phase 7 proposal): safety calls (SOS, "Baa!" ping, roll call). They need phone-to-phone commands,
carried over the relay when on and gossip when off.

Step 7 (built, untested on devices): safety calls. A Call is {kind, from, name, nonce, optional target, position}.
Kinds: sos (re-sent every 30 s while on), sos_off, baa (Bellwether -> one member), roll (Bellwether -> all),
here (reply, carries position). Delivery: sealed over the relay when on; otherwise carried in the gossip
message (up to 4 calls, 3 hops, 2 minutes), with each phone bridging between the two channels. Each call is
handled once (sender + nonce), stale ones are dropped, relay payloads carry a timestamp to stop replays.
Gossip speeds up to 15 s while a call is live. Baa plays a synthesized bleat (assets/sound/baa.wav) on loop up
to 30 s with vibration; members can opt out. SOS also forces precise GPS while on.
Limits: Bluetooth delivery is hop-by-hop at 15-45 s per hop and needs phones in range of each other; a call can be
forged by anyone who knows the herd code (same trust as joining); Baa plays at media volume; the bleat sound has
not been listened to on a phone. SOS tells the herd only. It does not contact emergency services.

Step 8 (built, untested on devices): outing tuning. Presets (Everyday 25 s, Kids 15 s, Festival 45 s, Hike 60 s,
Ski 90 s) set `strayAfter`, used for straying, missing members and the member list. Quiet time (15/30/60 min) mutes
stray and missing-member buzzing but never SOS or calls. Pasture: a circle around where you stand (50 m to 1 km),
stored on this phone only; one buzz when you leave, again only after you come back and leave. Limits: the preset is
per phone (not shared), the pasture is not shared, and the pasture is checked on the evaluation tick, so in sleepy
mode (GPS every 30 s) a short exit may be noticed late.

Step 9 (built, untested on devices): shared outing. New call kind `outing` with a small data string
("preset;lat;lon;radius", or "preset;;;" for no pasture). The Bellwether taps Share in the Outing sheet; it is
re-sent every 5 minutes (so late joiners catch up) and immediately whenever the Bellwether changes the preset or
pasture. A phone adopts it only if the sender is a member it already knows to be a Bellwether; malformed data is
ignored. The Bellwether also gets one buzz and a banner when a member's freshest known position (live relay, then
gossip, then "heard nearby = near me") is outside the pasture. Limits: if a member's identity has not been read yet
the first share is ignored until the next re-send; anyone who can pose as a Bellwether in the relay hello can set it
(same trust as joining); quiet time stays personal and is not shared.

Step 10 (built, untested on devices): battery sharing. New call kind `batt` with data "level;charging". Each
phone reads its battery every 2 minutes and sends it every 5 minutes, or at once when it crosses 20, 10 or 5 percent
or starts or stops charging. Members at 20 percent or lower and not charging (report under 20 minutes old) show a red
line; the Bellwether sees every member's level and gets one buzz per member who runs low. Limits: reports ride the
same call channel as SOS (relay, or Bluetooth gossip with up to 3 hops and a 2-minute life), so a phone out of reach
shows its last report until it goes stale after 20 minutes; the Bellwether handoff idea was left out because the
Bellwether role is advertised in the immutable member-info characteristic and the relay hello.
