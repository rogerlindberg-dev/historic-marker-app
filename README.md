# Road Markers

A personal iPhone app for the car. While you drive, it watches for historic
markers about one minute ahead (about 1 mile at 60 mph, half a mile at 30 mph),
asks out loud whether you'd like to hear one, and reads the inscription if you
say yes.

## What's in version 1

- **Drive screen** with big Start / End, Yes / No and Stop buttons, sized for a dash mount.
- **Speed-based alerts**: asks about markers ahead of the car in its direction of travel,
  one at a time, once per drive.
- **Voice answers**: say "yes" or "no" after the question (the buttons work too).
- **Read aloud** in an iPhone voice of your choice, pausing (or lowering) music and other apps while it speaks.
- **Full inscriptions**: HMdb's download files have no inscription text, so the first time a marker
  is read the app fetches that one marker's HMdb.org page and saves the text on the phone.
- **Car audio** setting: *Car stereo* (best sound over Bluetooth or CarPlay) or *Like a phone call*
  (uses the car's hands-free channel, which most cars play over FM, AM or satellite radio).
- **Map** of nearby markers; tap one to read its text or hear it while parked.
- **Heard list** of markers you've listened to; these are skipped on later drives (setting).
- **Offline marker data**: markers are imported once from a CSV or JSON file and stored on the phone.

## Building and installing (on a Mac)

1. Open `HistoricMarkers.xcodeproj` in Xcode (16 or later).
2. Select the **HistoricMarkers** target, open **Signing & Capabilities**, and choose your
   Apple ID's team under **Team**. If Xcode says the bundle identifier is taken, change
   `dev.rogerlindberg.HistoricMarkers` to something else unique.
3. Plug in the iPhone, pick it as the run destination at the top of the window, and press **Run** (⌘R).
4. First time only, on the iPhone:
   - Turn on **Settings → Privacy & Security → Developer Mode** and restart when asked.
   - With a free Apple account, trust the developer under
     **Settings → General → VPN & Device Management**.
5. When the app asks, allow **Location**, **Microphone** and **Speech Recognition**.

With a free Apple account the installed app stops opening after 7 days; run it from
Xcode again to refresh it. A paid Apple Developer Program membership removes that limit.

## Loading markers

Settings → **Import marker list…** accepts:

- **CSV** with at least `Title`, `Latitude` and `Longitude` columns, plus optional
  `Inscription`, `Subtitle`, `Erected By`, `Marker ID`, `Link` and `State` columns.
  Column order doesn't matter, and HMdb-style headers such as `Latitude (minus=S)` are recognized.
- **JSON**: an array of objects with `id`, `title`, `inscription`, `latitude`, `longitude`
  and optional `subtitle`, `erectedBy`, `url`, `region`.

Importing again adds to the list; markers with the same ID are updated.

Marker data comes from [The Historical Marker Database (HMdb.org)](https://www.hmdb.org/),
used here for personal, non-commercial use with attribution, per its
[copyright terms](https://www.hmdb.org/copyright.asp).

## Project layout

- `HistoricMarkers/Model`: markers, settings, history, CSV/JSON import.
- `HistoricMarkers/Services`: location, alert logic, speech, voice answers, and the drive coordinator.
- `HistoricMarkers/Views`: Drive, Map, Heard and Settings screens.
- `Config/Info.plist`: background modes (location and audio) so alerts keep working
  with the screen locked or another app in front.
