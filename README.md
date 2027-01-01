<p align="center"><img src="docs/icon.png" width="140" alt="Herd Instinct icon: three sheep"></p>

<h1 align="center">Herd Instinct</h1>

<p align="center"><b>Stay together. If you wander off, your phone buzzes and points you back.</b></p>

<p align="center">
  <img alt="status: alpha" src="https://img.shields.io/badge/status-alpha-B79BD0">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-iOS%20%2B%20Android-8EC5EA">
</p>

> **⚠️ Alpha software.** Step one of a bigger idea. It has been analysed and built for Android,
> but it has **not yet been tested on real phones**, and the iOS build hasn't been compiled.
> Expect rough edges, and don't rely on it for anyone's safety, especially children or anyone vulnerable.

## Download (Android alpha)

**[Get the APK from Releases](https://github.com/jos-jason/herd-instinct/releases/tag/v0.4.0-alpha)**: pick `herd-instinct-0.4.0-alpha-arm64.apk` for nearly any modern phone.
Install it on two or more phones, join the same herd code, and walk apart. It is debug-signed for sideloading (Play Protect may warn), needs Android 7.0+, and there is no iPhone build yet.

## How it works

Herd Instinct is a small cross-platform app that lets people who have it voluntarily **join a herd**.
It leans on Bluetooth Low Energy, with only a little GPS, so it works without internet or accounts.

![How Herd Instinct works: join with a code, stay together, stray and get buzzed](docs/how-it-works.svg)

1. **Join.** Everyone types the same herd code. The code is hashed into a Bluetooth service ID, so only
   phones using the same code notice each other.
2. **Stay together.** Every phone quietly broadcasts that ID and scans for it. Hearing anyone means you're with the herd.
3. **Stray.** Once you've heard the herd and then hear nobody for 25 seconds, your phone buzzes
   (repeating every 10 s) and the screen turns black with an arrow pointing back toward where you last had them.

![The two main screens](docs/screens.svg)

## What works in the alpha

- Join and leave a herd by code, with the last herd remembered on relaunch
- Bluetooth presence detection (broadcast and scan together)
- Straying detection, vibration pattern, and a compass arrow back to the spot where the herd was last heard
- Keeps running with the screen off: an Android foreground service, and iOS background location and Bluetooth modes
- **Bellwether:** switch it on when joining. The Bellwether's phone buzzes and shows a purple banner with an arrow when a herd mate drops out of range
- **Member list:** everyone sees herd mates by name, who is in range, and an arrow toward anyone who has dropped out (to where you last heard them)
- **QR joining:** any member can tap the QR icon to show the herd's join code; newcomers tap "Scan a herd QR code" on the join screen. The QR holds only the herd code
- **Optional live locations:** turn on "Live locations" and point the app at a relay server (see [`server/`](server/README.md)) so arrows follow where people are *now*. Off by default, and **end-to-end encrypted** with a key from the herd code so the relay only sees sealed messages (use the dice button for a strong code). Bluetooth keeps working with no internet
- **Battery-aware:** cheap, low-accuracy location while the herd is together; GPS and compass only wake when someone is lost (see [`docs/battery-and-next.md`](docs/battery-and-next.md))
- **Map navigation:** the Bellwether can tap Navigate on a missing member (banner or list) for walking directions in Apple Maps or Google Maps. A straying phone gets "Walking directions" back to the herd. With live locations on, it routes to where they are now; otherwise to where they were last heard, and says so
- **Gossip between phones:** phones quietly tell each other "I saw Sam 12 s ago, about here", up to 3 hops. A herd can be longer than one phone's Bluetooth range, a member someone else can still see doesn't trigger a false "wandered off", and arrows can point to where a neighbour last saw them, with no internet
- **Safety calls:** hold **SOS** to tell the whole herd where you are (refreshed every 30 s, with Navigate for everyone else); the Bellwether can ring a member's phone with a loud **Baa!** (members can opt out on the join screen) and run a **roll call** that shows who has checked in. Calls travel over the internet relay when it is on and hop phone to phone over Bluetooth when it isn't. **SOS does not call emergency services.**
- **Outing:** pick a preset that sets how long a missing signal is believed (15 s for kids at the park up to 90 s for a ski day), switch on quiet time for a planned split, and draw a **pasture** circle that buzzes this phone if you leave it. The Bellwether can **share** the preset and pasture with the whole herd (members follow it and see who set it), and gets an alert when a member's last known position is outside the pasture.
- **Battery sharing:** each phone tells the herd its battery level (every 5 minutes, or at once when it drops to 20, 10 and 5 percent or starts charging). Members at or under 20 percent show a red "Battery low" line; the Bellwether sees everyone's level and is buzzed once when someone runs low.
- A "pretend I wandered off" test button, so you can see the buzz and arrow with one phone

## Known limits

- **The arrow points to where you last heard the herd, not where they are now.** Bluetooth can't share
  positions once you're out of range. Turn on Live locations with a relay server to fix this.
- An iPhone in the background advertises in a way only other iPhones can see, so Android may miss a backgrounded iPhone.
- Herd members are counted by Bluetooth address, which iOS rotates, so counts can be off by a little.
- Names come from a quick Bluetooth connection to each new phone, which can be slow or fail on a busy herd; it retries.
- Nothing stops two people choosing Bellwether; both get alerts.
- Not yet tested with real people walking apart.

## Roadmap

| Phase | What | Status |
|---|---|---|
| 1 | Join a herd, buzz the strayer, arrow toward the herd | built (alpha) |
| 2 | Background reliability, sheep icon | built (alpha, untested on devices) |
| 3 | A "Bellwether" who leads the herd, a member list, a straying alert for the Bellwether | built (alpha, untested on devices) |
| 3.5 | Optional live-location relay, QR joining, adaptive low-power GPS | built (alpha, untested on devices) |
| 10 | Battery sharing: the herd sees whose phone is about to die | built (alpha, untested on devices) |
| 9 | The Bellwether shares the preset and pasture with the whole herd, and is told when a member leaves the pasture | built (alpha, untested on devices) |
| 8 | Outing presets (kids / festival / hike / ski), quiet time, a pasture circle that warns you if you leave it | built (alpha, untested on devices) |
| 7 | Safety calls: SOS, Baa! ping, roll call (relay + Bluetooth gossip) | built (alpha, untested on devices) |
| 6 | End-to-end encrypted live locations, strong-code generator | built (alpha, untested on devices) |
| 5 | Gossip between phones (multi-hop mesh) | built (alpha, untested on devices) |
| 4 | Map navigation from the Bellwether to a strayed member | built (alpha, untested on devices) |

## Layout tests

`test/layout_test.dart` draws every screen and sheet at three phone sizes (320x568 up to 411x800) and three text sizes (up to 2x) with very long names and codes, and fails on any overflow.

## Run it

You need [Flutter](https://docs.flutter.dev/get-started/install) and two physical phones (Bluetooth doesn't work in simulators).

```bash
flutter pub get
flutter run
```

Join the same herd code on both phones, then walk apart. See [`PLAN.md`](PLAN.md) for the notes behind the design.

## Look

Mostly black on white, with light grass green, sky blue and thistle purple as accents.
The icon is three sheep, drawn by [`tool_icon.py`](tool_icon.py).
