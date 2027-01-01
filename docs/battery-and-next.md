# Battery plan and what's next

> Numbers below are design intent, **not measurements**. Step zero of the next phase is to measure
> on real phones (Android: `adb shell dumpsys batterystats`; iOS: Xcode Energy gauge).

## Principle: spend energy only where someone is lost

When the herd is together, Bluetooth already says "everyone's here". So the phone idles.
Precision wakes up only when it is needed, and goes back to sleep afterwards.

| Factor | Together (sleepy) | Someone lost (alert) | Status |
|---|---|---|---|
| **GPS / location** | low accuracy (Wi-Fi/cell), 30 m filter, 30 s interval | high accuracy, 5 m filter, 3 s | built (`power.dart`) |
| **Compass** | off | on, only to draw an arrow | built |
| **Relay uploads** | every 60 s if moved 25 m, else every 5 min | every 5 s if moved 5 m | built |
| **Evaluation timer** | every 4 s | every 1 s | built |
| **GATT name reads** | once per new phone, then cached by member id | same | built |
| **Alert hold** | stays alert 20 s after the last problem, to avoid flapping | | built |
| **Screen** | the straying screen is pure black (cheap on OLED) | | built |
| **BLE scan duty** | plugin scans at its default mode | | next: native low-power scan filters |
| **BLE advertise interval** | default | | next: low-power advertising on Android |
| **Android wake lock** | currently held by the location service | | next: measure with and without |
| **Gossip reads** | one short connection to one neighbour every 45 s | every 15 s | built (cost unmeasured) |
| **Safety calls** | gossip speeds up to every 15 s while a call is live, then relaxes | GPS goes precise while an SOS is active | built (cost unmeasured) |
| **Network** | relay is off by default; one socket when on | | built |

## Next battery work (in order)

1. Measure a one-hour walk with 3 phones: drain per hour in sleepy vs alert.
2. Android: write a small native scanner using `SCAN_MODE_LOW_POWER`, hardware scan filters on the herd UUID, and batched results.
3. Try dropping the wake lock; Bluetooth callbacks and the foreground service may be enough.
4. Use the motion sensor to sleep GPS completely when the phone has been still for a minute (sitting at a picnic).
5. Adaptive stray threshold: stretch the 25 s check when everyone is stationary.
6. (Built, phase 10) Battery level is shared with the herd. Next: warn the owner themselves at 15 percent and offer a low-power mode that relaxes GPS further.

## Cool things to build next

**Make the arrow real**
- **Precise direction when close:** iPhones (U1/U2 chips, Nearby Interaction) and newer Androids (UWB, Bluetooth 6 Channel Sounding) can measure real distance and direction to another phone within ~10-30 m, with no GPS at all. Perfect for the last stretch of finding a lost member.
- **Mesh gossip (built, phase 5):** phones pass along "I last saw Sam 40 s ago near here". Next: measure its battery cost, and let a phone that hears nobody still be found by gossip pulled from phones that hear it.

**Safety and trust**
- **End-to-end encryption (built, phase 6).** Next: stop trusting a typed code at all by putting a random key in the QR code.
- **Roll call, "Baa!" ping and SOS (built, phase 7).** Next: make Baa louder than the media volume (alarm stream on Android), and add a quiet "I'm OK" check-in.
- **Pasture (built, phases 8-9):** local circle, shareable by the Bellwether, with an alert when a member leaves it. Next: draw it on a map instead of "where I stand", and move its centre.

**Making it pleasant**
- **Smart presets and quiet time (built, phase 8).**  The Bellwether can share both with the herd (phase 9).
- **Apple Watch and Wear OS buzzes**, for when the phone is in a pocket or bag.
- **Trail breadcrumbs:** a faint line showing where a lost member walked.
- **Bellwether handoff:** pass the role to someone else with one tap.
- **Navigation follow-through (phase 4 is built):** re-send the route when a live position moves far, and an in-app map showing the whole herd.
