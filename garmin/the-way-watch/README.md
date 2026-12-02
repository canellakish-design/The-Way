# The Way Run (Connect IQ data field for the watch)

The Edge field's screen (`garmin/the-way-field`) made for a run on a round watch: one glance, nothing to
press or scroll. Its own app id, so it never replaces the Edge field. Built Dec 1 2026 on branch `watch-field`.

## Devices (SDK 9.3.0 Device Reference, read Dec 1 2026)
| id | watch | screen | data field memory |
|---|---|---|---|
| fr970 | Forerunner 970 | 454 x 454 round, 65536 colours | 131072 bytes |
| fenix947mm | fenix 9 47 mm and 51 mm | 454 x 454 round, 65536 colours | 131072 |
| fenix9pro47mm | fenix 9 Pro 47 mm | 454 x 454 round, 65536 colours | 131072 |
| fenix9pro51mm | fenix 9 Pro 51 mm | 466 x 466 round, 65536 colours | 131072 |
| fenix9prosolar47mm | fenix 9 Pro Solar 47 mm | 260 x 260 round, 64 colours | 131072 |
| fenix9prosolar51mm | fenix 9 Pro Solar 51 mm | 280 x 280 round, 64 colours | 131072 |

The Connect IQ API level per device is in each device's `compiler.json`, which the SDK Manager downloads; on
the Zwift Lab PC only `edge1050` is downloaded (6.0.3), so the watch API levels were not read.

## The screen (one-field page)
- ring round the edge in the colour of the bucket now (blue LOW, amber HIGH, red PEAK)
- top line: the session's name; "on plan 87%" once a planned step is being run; "lines not set" with no lines
- three bars LOW / HIGH / PEAK: time run in each, out of the plan when The Way sends one; the number under each
  is what is left (or +over); the bucket now is lit
- heart rate, big, in the bucket's colour
- pace (watch's own units) | decoupling % from 20 minutes (green under 5, yellow 5 to 10, red over 10)
- time | minutes above the VT2 line
- the next calendar event's countdown, from The Way

In a smaller slot of a multi-field page: heart rate in the bucket's colour, pace under it.

## Settings (Garmin Connect app → the watch → Connect IQ → The Way Run → Settings)
- Low to high line (VT1 heart rate), High to peak line (VT2 heart rate): 0 by default. 0 takes The Way's line
  when the phone answers at the start; a number set here wins (run lines can differ from bike lines).
- Send the run to The Way: off by default. The site files what it gets as a ride; leave off until it knows runs.
- The Way's address.

## Build (Zwift Lab PC)
1. SDK Manager: download the device files for fr970 (and the fenix 9 you keep). Needs the Garmin sign-in.
2. From this folder:
   `monkeyc -d fr970 -f monkey.jungle -o bin/TheWayWatch.prg -y <developer_key.der> -r -w`

## Put it on the watch (by hand)
1. Plug the watch into the PC by USB; it shows as a device (MTP) in File Explorer.
2. Copy `bin/TheWayWatch.prg` into `GARMIN\APPS` on the watch. Unplug.
3. On the watch: Run → hold menu → Run Settings → Data Screens → add a screen → Layout one field →
   Connect IQ → The Way Run.
