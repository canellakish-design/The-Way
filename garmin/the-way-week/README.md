# The Way Week (Connect IQ widget for the watch)

The training week from intervals.icu on the Forerunner 970 and the fenix 9 Pro. Built Dec 3 2026 on branch
`week-boxes` (Harry: "For the way. 7 boxes. Each box a day.", "Top to bottom with an arrow that goes thru the
schedule.", "The arrow need to be time."). Its own app id, so it never touches The Way Run field.

## The screen
- Seven day boxes, Monday at the top to Sunday at the foot. The chosen day sits in the middle, where the round
  screen is widest; it opens on today. Up and down (or a swipe) move a day.
- One time line runs down through the boxes: the top of Monday's box is Monday 12:00 AM, the foot of Sunday's is
  Sunday midnight. Each session sits on the line at its start time, a bar as long as its planned minutes, its time
  to the left (6:00a) and its kind and minutes to the right (RIDE 65m, LIFT 45m, RUN 35m, WALK 45m; TEST or HARD
  when there is room).
- The arrow's point is now. The line above it is light (gone), below it dark (to come). It moves through the day.
- Colours as the training blocks page: done green, missed red, under way amber, to come white. A day with every
  session done is filled green. Today's box is outlined amber. A day with nothing is REST; a "NO RUN - ..."
  entry shows grey as OFF and the rest of its name.
- Select, or a tap on a box, opens the day: each session's full name, its time, minutes and state. Back returns.
- The glance (in the widget loop): today's next session with its time, and the week as seven small boxes.

## Where the week comes from
The watch asks The Way's site over the phone (Garmin Connect app on the phone, Bluetooth):
`GET <The Way's address>/.netlify/functions/api/garmin/week?today=YYYY-MM-DD` with the header `x-the-way-app: 1`
(the same way The Way Run asks for the day's session). The site reads intervals.icu with the key it already holds
on Netlify (`bridge/week.js`); the watch never holds a key. The answer is saved on the watch, so the glance and the
week still show (marked "saved 5:02a") when the phone is out of reach.

Until `bridge/week.js` is on the live site the watch says "The Way has no week yet (site not updated)".

## Builds
- `monkey.jungle`: the watch build, the week from The Way.
- `sample.jungle`: the simulator build, a made up sample week drawn round the simulator's clock, no phone or site.
  Never put it on the watch.

Fonts: Roboto Condensed drawn to size (Graphics.getVectorFont, API 4.2) so three sessions fit a box on the
454 and 466 screens; on a watch without it the built in fonts are used and a full box shows two and "+1".

## Devices (SDK 9.3.0 Device Reference, read Dec 3 2026: each takes a widget, glance memory 65536)
fr970 454x454, fenix947mm 454x454, fenix9pro47mm 454x454, fenix9pro51mm 466x466, fenix9prosolar47mm 260x260,
fenix9prosolar51mm 280x280.

## Build (Zwift Lab PC)
1. SDK Manager: download the device files for fr970 and fenix9pro51mm. Needs the Garmin sign-in.
2. From this folder, with Java from `Documents\Garmin\jdk-21\bin`:
   `java -jar <sdk>\bin\monkeybrains.jar -o bin\TheWayWeek-fr970.prg -f monkey.jungle -y <developer_key.der> -d fr970 -w`
   and again with `-d fenix9pro51mm -o bin\TheWayWeek-fenix9pro51mm.prg`.

## Put it on the watch (by hand)
1. Plug the watch into the PC by USB; it shows as a device in File Explorer.
2. Copy the .prg built for that watch into `GARMIN\APPS`. Unplug.
3. On the watch: from the watch face, scroll the glance loop to the end, Edit, add The Way Week.
4. The phone's Garmin Connect app must be connected for the week to load.
