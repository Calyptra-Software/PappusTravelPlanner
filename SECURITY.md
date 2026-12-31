# Security Policy

## Reporting a vulnerability

Please don't open a public issue for something that could be used against people
before there is a fix. Two private routes:

- **GitHub** — the *Report a vulnerability* button on this repository's
  *Advisories* page, under the security tab.
- **E-mail** — info@calyptra-software.org.

Either is fine; the first keeps the discussion attached to the repository. Say
what you did, what happened, and what you expected instead — a crafted file, a
link, or a request that triggers it is worth more than a description of it.

This is a spare-time project, not a company with an on-call rotation. You should
have an acknowledgement within a week. If you don't, assume the mail went astray
and try the other route rather than assuming you are being ignored.

## Supported versions

The most recent release, and only that one. There is a single line of releases
and no maintenance branch behind it: a fix ships as a new version rather than as
a patch to an old one. The version string is on the *About* screen — it is the
first thing worth putting in a report, because it names the build exactly
(e.g., `1.4.0+5`, build number included).

## What this app actually exposes

Worth stating plainly, because the attack surface of an offline app is small but
not empty:

**It reads files it did not write.** Through a file picker or the share sheet:

* A `.tpt` trip bundle, parsed by `TripBundle.fromJson`
  (`lib/features/sharing/trip_bundle.dart`). Its notes are shown as Markdown, read by
  `parseNote` (`lib/core/format/note_markup.dart`) with the `markdown` package. A link in
  a note is opened only when tapped, and only if it is a web, e-mail or phone address;
  images in a note are never loaded.
* A `.gpx` track, parsed by `parseGpx` (`lib/features/map/gpx.dart`) using the
  `xml` package, and stored as packed coordinates — the file's markup is never
  kept and never re-read. A bundle may also carry an already-packed line, which
  `decodeTrackPoints` (`lib/data/database/track_points.dart`) reads back and
  which is therefore held to the same standard as the file it came from.
* **Images**, attached to part of a trip: decoded, scaled and re-encoded to JPEG
  by the `image` package (`lib/features/attachments/attachment_import.dart`).
  Identifying the format means offering the bytes to every decoder that package
  has, which is the widest piece of foreign-format parsing in the app.
* **Any other file**, attached the same way and stored byte for byte, up to a
  size limit. It is never parsed — the app has no reading for it and hands it
  back to the operating system unchanged when it is opened or shared.

A malformed file of any kind should produce a clean refusal and nothing else.
Anything beyond that — a crash that leaves the database inconsistent, an import
that writes outside the trip it was told to create, a value that ends up
somewhere it is not escaped — is worth reporting.

**It exchanges trips through a folder, where you set one up.** On Android, Linux and
Windows a trip can be connected with a folder that others can access too
(`lib/features/sharing/folder/`). On Android you pick it in the system's dialog, which gives
the app access to that one folder until you disconnect and needs no permission.
The app then writes that trip there, with its photos and files, **unencrypted**, and reads
the `.tpt` files of other devices from it. It contacts nobody for this: whatever keeps the
folder the same on several devices is another program of your choice. Anyone who can read the
folder can read the trip, and anyone who can write to it can propose changes, which reach
the trip only after you have seen and merged them, except for a new order of its entries.
Disconnecting leaves the files where they are. Names of files the app writes or deletes
there are built only from ids of a fixed form, never from other text in a file.

**It keeps attached files inside the database**, not beside it, so everything
already true of that file is true of them: see *The database is not encrypted*
below. The one exception is **opening** a document: another program cannot read
the database, so the file is copied into the app's own cache directory
(`opened/`) and handed over from there — on Android through a non-exported
`FileProvider` that serves only that folder and grants the viewer read access
to the one file. On the web it is shown in a new browser tab instead, and
nothing is written. The copy stays until the next document is opened, which
replaces it; the viewer may keep its own record of having opened it.

**It reads one thing out of a photo, and drops the rest.** A picture attached
through *Add photo* has its EXIF searched for the position the camera recorded,
which is lifted into a field of its own — visible in the attachment's sheet, and
clearable there. Everything else EXIF can hold (the camera body, the serial
number, the moment it was taken) does not survive the re-encoding and is not
stored anywhere. That is a deliberate reduction and not an accident of the
format: `attachment_import.dart` clears the metadata before writing, and there is
a test standing on it. A photo taken with *Take photo* is treated the same (below). Such
a photo leaving the app again — through the share sheet — carries the position only in the
sense that the app knows it; the bytes handed out are the stripped ones.

On **Android** there is usually nothing to read, and putting it back is a switch
the user throws. Since Android 10 the system zeroes the coordinates in a
photograph before handing it to an app that does not hold
`ACCESS_MEDIA_LOCATION`. That permission is now declared, and *Read where a photo
was taken* in settings is the only thing that ever asks for it — off on a fresh
install, and off is exactly the behavior described above: the photograph is
attached without a position, and the app says so rather than leaving it
unexplained.

With the switch on, the position the file carries is kept — and a photograph
that arrives without one is asked about a second time, by the URI the picker
handed over, against the original the system will serve to a process holding the
permission (`MediaStore.setRequireOriginal`, in `MediaLocationBridge.kt`). Two
numbers come back across that channel and nothing else: the picture that is
stored is still the re-encoded, EXIF-stripped copy, and the position still lands
in the column it has always landed in, visible in the attachment's sheet and
clearable there. The file chooser is the same one either way.

**Switching it off again is enforced by the app, because it cannot be enforced
by the system.** An Android permission cannot be handed back from inside an app:
once granted it stays granted until it is revoked in the system settings, and
the system goes on handing over unredacted photographs in the meantime. So with
the switch off the app **drops** whatever position the bytes turn out to carry,
rather than merely declining to ask for it — otherwise the control would read
"off" while the coordinates went on being stored. Switching off says this, and
offers the system screen where the grant itself can be taken away.

What the permission is **not** used for is worth saying, because its name is
broader than this use of it. The app does not enumerate the shared collection —
that would be `READ_MEDIA_IMAGES`, which is deliberately not declared — and asks
only about a file the user has just picked, one at a time, while the import is
running. The grant taken on that file is transient and never persisted, so the
app holds no standing access to anyone's photo library.

**A photo can be taken from inside the app, by the device's camera app.** On Android,
*Take photo* starts the installed camera app and gives it write access to one file in this
app's own cache directory (`captured/`), through the same non-exported `FileProvider`. The
access is withdrawn when the camera closes, and the file is deleted once the photo has been
read into the database. This app does not use the camera itself and does not declare the
`CAMERA` permission. If location is switched on and the app may use it, the photo is stored
with the place it was taken: the position the camera wrote into the file, or else the
device's own position at that moment. The location permission is asked for when the button
is pressed; without it no position is stored, even if the file carries one. *Read where a
photo was taken* does not apply to these photos.

**A file attached through *Add file* is kept exactly as it arrived, metadata and
all** — including one that happens to be a picture, which is a thing people do
deliberately with a ticket sent as a `.png`. Nothing is re-encoded there and so
nothing is stripped: whatever EXIF the file carries stays in it, is stored, and
travels in a `.tpt` bundle. That is what filing something as a document means,
and it is the user's choice which of the two doors a file comes through. Such a
file is never given a position of its own and never appears on the map.

**It opens databases it did not create.** On desktop the settings screen will
point the app at any `.sqlite` a file picker hands back, and the app writes to
it. The header check (`kApplicationId`) is a sanity check, not a security
boundary.

**It parses replies from six network services.** The connection search talks to
`https://api.transitous.org` (`lib/features/transport_search/data/motis_client.dart`),
or instead to a MOTIS server you set in its settings,
the route planner to `https://brouter.de` (`lib/features/route_planner/data/brouter_client.dart`),
or instead to a BRouter server you set in its settings,
and for a ski section to `https://overpass-api.de`
(`lib/features/route_planner/data/ski/overpass_client.dart`), or an Overpass server
you set instead, whose answer is also kept in the app's cache directory and read again
from there. The heights of a ski section or a straight line come as terrain tile images from
`https://tiles.mapterhorn.com` (`lib/features/route_planner/data/terrain_tiles.dart`), or
a server you set instead, decoded by the `image` package's PNG and WebP decoders only
(`lib/features/route_planner/domain/terrain.dart`) and kept in the cache directory as
well. Exchange rates come from `https://api.frankfurter.dev`
(`lib/features/costs/data/exchange_rate_client.dart`), or a Frankfurter server you set
instead. The map fetches tile images from the server of the chosen map style
(`lib/features/map/basemap.dart`): `tile.openstreetmap.org` by default, and
`tile.opentopomap.org`, `tile-cyclosm.openstreetmap.fr`, `tile.openstreetmap.fr` or
`tile.memomaps.de` only once a style using them has been picked, `tiles.opensnowmap.org`,
`tiles.openrailwaymap.org` or `tiles.openseamap.org` only while their overlay is switched
on, and a tile server you set yourself only while its style is picked. A hostile or
compromised reply should not be able to do more than produce a wrong or empty result,
or a wrong picture. The
web build parses a third kind of reply, font files from Google (see below);
those are read by Flutter's renderer, not by code in this repository.

**It accepts deep links.** `pappus://trip?id=N`, used by the Android home-screen
widget to open a trip.

**It reads the device's position, on request.** A map's locate button starts the
platform's location service and stops it again when the map is closed. The
button's setting is remembered, so a map opened later starts it again by
itself — but only where the permission has already been granted: the dialog
appears on a press and at no other moment, and switching the mark off stops
the app asking for a position again. The connection search's *Use my position*
is the second such press: it starts the service, takes one reading as the
endpoint of that search, and releases it again immediately. *Navigate* on a planned
route is the third: the service runs while the navigation screen is open and stops
with it. *Take photo* is the fourth, and the only one whose reading is stored: the
service runs until a position is found, at most 20 seconds after the photo has been saved,
and the position is stored with it, where it can be seen and removed. The reading
of the other three is held in memory for as long as it is on screen — it is not
written to the database, does not go into a `.tpt` bundle or any other export, and is
not sent anywhere, except as the start of the way back to the route when *Way back* is
pressed while navigating (below). See *What is deliberately not a vulnerability* below
for what the tile server does and does not learn from it.

## Verifying a release

Every APK released here is signed, and the SHA-256 fingerprint of the signing
certificate is what identifies it as one of ours:

    1.11.0 and later      5bb5d79192cca90b847d80924e859762fc269f7e1e9fd35d5f71c398ec355fcb
    1.10.0 and earlier    a2568e7004c1c365c7dfeba050112f3ecf844de4c1973806653f3d5790d70e44

To check a file against one of them:

    apksigner verify --print-certs app-arm64-v8a-release.apk

Look for the line ending in `certificate SHA-256 digest`; what precedes it
differs between versions of the tool.

There are two fingerprints because the key was changed once, deliberately, with
1.11.0 — which is why that release had to be installed fresh rather than over
its predecessor. The older certificate is named `CN=Android Debug`, and that is
not what it looks like: it was the key Android generates for debug builds, kept
and used for release builds from the app's first day. Replacing it is what the
change was for. It says nothing about how those APKs were built, and they are
what they claim to be.

Android enforces the fingerprint by itself on every update — a build signed with
a different key is refused rather than installed — so checking it by hand is for
the *first* install, and for any copy that came from neither this repository's
releases page nor F-Droid.

It is not the same number as the file hashes published alongside a release in
`SHA256SUMS.txt`. Those are hashes of the release files: they differ from release to
release and answer whether a download arrived intact. The fingerprints above do
not change, and answer who signed it.

**F-Droid ships the APKs released here, unchanged.** It builds every release from
source itself and publishes the APK from this repository only if its own build
matches it; F-Droid never signs Pappus with a key of its own. So an install from
F-Droid carries the fingerprint above for 1.11.0 and later, and updates from either
source install over each other. Checked for 1.13.2, the first version on F-Droid: its three APKs there
are byte-identical to the ones on the releases page.

**The Linux, Windows and web packages are not signed.** The `.tar.gz`, the AppImage, the
Windows `.zip` and the web `.zip` carry no signature, which is also why Windows SmartScreen warns before
the first start. So there is nothing to check them against but `SHA256SUMS.txt`, and that
file comes from the same release page. It shows that a download arrived intact. It
does not show who built the file.

## What is deliberately not a vulnerability

**The database is not encrypted.** It is an ordinary SQLite file, and being able
to copy it, open it, back it up, and carry it to another machine is the whole
premise of the app. Anyone who has the file has the trips in it. If that matters
for your threat model, the answer is disk encryption underneath, not something
this app can add on top without giving up what it is for.

**The exports are plaintext too** — `.tpt`, `.ics` and the PDF are all meant to
be handed to other people and other programs. An attachment handed to the share
sheet, or opened in another program, is likewise a plain copy of the file.

**Attachments travel with a shared trip.** A `.tpt` bundle carries every photo
and file on the trip, Base64-encoded — it is the one lossless export, and an
attachment exists nowhere but in the database, so a bundle that named one
without carrying it would be handing over a broken reference. A photo's stored
*position* travels with it, which is worth knowing before sharing: the EXIF the
camera wrote is gone, but where it was taken is a column of the row, shown in
the attachment's sheet and clearable there. The PDF prints pictures only when
that section is ticked, and it is off until someone ticks it.

**A shared trip also carries its history**, so that copies of it can be told apart. That
is random ids for its entries and for the app sessions that changed them, and which session
changed which field in what order, without names or times. An entry deleted after the trip
was first shared leaves its id behind, not its contents. For a removed participant that id
is a hash of the name, which somebody who guesses the name can confirm.

**There are no accounts and no server of ours.** Nothing to authenticate to,
nothing held anywhere but on your device.

**The connection search tells Transitous what it must.** A place query, a date,
and a time go to the routing service, or to the MOTIS server set in the settings
instead, along with a `User-Agent` naming the app
and linking this repository — its
[usage policy](https://transitous.org/api/) asks for exactly that. Searching a
connection without telling anyone where and when you want to go is not a thing
that can be built.

**The route planner tells the router the points of the route.** The coordinates of
the points you set on its map and the way of travel you chose go to `brouter.de`, or to
the BRouter server set in the settings instead, with the same `User-Agent` (except
from the web build, see below). Nothing is sent before the second point is set, and nothing for
a section drawn as a straight line. While navigating, *Way back* sends the position the
device is at and a point of the route, once per press. The server's
[privacy policy](https://brouter.de/privacypolicy.html) says it logs the address a
request came from, the user agent and the requested coordinates, and keeps the logs
for two weeks and their backups for ten days more.

**A ski section tells Overpass the area it lies in.** Routing over pistes and lifts
happens on the device, over map data loaded for the area: the first time a ski section
is routed there, a rectangle around its points, about three kilometers wider on every
side and at most 30 km across, goes to `overpass-api.de`, or to the Overpass server set
in the settings instead, with the same `User-Agent` (except from the web build, see
below). The points themselves are not sent. The area's data is kept on the device for 30
days, so routing in it again asks nothing.

**Heights tell Mapterhorn which terrain tiles a line crosses.** Once a ski section is
routed, or a section is drawn as a straight line, the tiles under it, squares about seven
kilometers wide in the Alps, are fetched from `tiles.mapterhorn.com`, or the server set in
the settings instead, with the same `User-Agent` (except from the web build, see below).
The line itself is not sent, but the squares narrow down where it runs. Each tile is kept
on the device for 30 days. Mapterhorn is served by Cloudflare, and its [privacy
policy](https://mapterhorn.com/privacy-policy/) says it stores the address a request came
from, the user agent, the referrer and the requested tile for up to 30 days.

**Fetching exchange rates tells Frankfurter the base currency.** Only when *Update rates*
is pressed in the currency settings, the code of the base currency goes to
`api.frankfurter.dev`, or the Frankfurter server set in the settings instead, with the same
`User-Agent` (except from the web build, see below). The answer holds the rates of every
currency the server knows, so which other currencies you keep is not sent. Frankfurter is
served by Cloudflare, and its [site](https://frankfurter.dev/) says the service itself does
not collect or log personal data, IP addresses or request URLs.

**The map tells its tile server which tiles it is looking at.** Opening a trip's
map requests the image tiles covering it, which means the server of the chosen
map style, OpenStreetMap unless you picked another, and of any overlay switched on
sees the area you are looking at, along with a `User-Agent` naming the app and its version — the
[OpenStreetMap tile usage policy](https://operations.osmfoundation.org/policies/tiles/)
requires that identification. Tiles are cached, so panning back over ground
already seen asks for nothing. No coordinate of yours is ever *sent*: a tile is
addressed by a grid square, and which entries of your trip sit inside it is
something only your device knows.

**In a browser, the app is identified by the page instead.** A web page cannot reliably name
itself in a `User-Agent`: Chrome replaces it with its own, and the tile server and the route
planner's server refuse a request that sets one. So the web build sends no `User-Agent` with
tiles, a route, a ski area, heights or exchange rates, and one with a connection search only
where the browser lets it through (Firefox does). Both policies accept the page's `Referer`
in its place, which means the servers see the address the app is served from.

**The web build fetches fonts from Google when text needs them.** A browser
renders this app with Flutter's own engine, which cannot use the fonts installed
on the computer. When text contains characters that the bundled fonts don't
have, the engine downloads a matching Noto font from `fonts.gstatic.com`. That
applies to the Chinese interface as a whole, and in any language to an emoji or
a place name in another script. Google then sees that request: your IP address,
the address of the page, and which slices of the font were needed, though not
the text itself. The
Android, Linux and Windows builds use the system's fonts and make no such
request; a missing font there shows as empty boxes. Whoever hosts the web build
can serve the fonts themselves by setting Flutter's `fontFallbackBaseUrl`.

**The map can show where you are, and tells nobody.** Pressing the locate button
asks the platform for the device's position; the mark it draws is the only thing
that happens with the answer. It is never stored and never transmitted — and in
particular it is not what the map is fetched with: a tile is addressed by grid
square, exactly as it is when the mark is off, so centering on yourself asks for
the same tiles as panning there by hand would. The mark follows nothing in the
background either: it stops reading the position when the map goes away.

**A track you record stays on the device.** Recording is the one thing that keeps
reading the position while the app is off screen, and it does so only between
your pressing record and your stopping it. Each position it keeps is written into
the app's database at once, so that what was recorded survives the app being
closed by the system, and it stays there until you file it onto a trip, as a
line, or throw it away. It is never sent anywhere. Like any line in a trip, a
filed recording leaves the device only in a file you export or share yourself,
and only as a line: the times of the positions are read once, to fill in when
your legs ran, and are not kept. A recording not filed yet is part of the
database, though, so a copy of the database you export carries it, times
included. On Android the recording runs in a foreground service, which is what
lets it continue with the screen off. It is started from the app, on the press,
so it needs no `ACCESS_BACKGROUND_LOCATION`, and the app does not declare that
permission.

**Spoken directions are said by another app.** With the voice switched on in
*Navigate*, which it is not until you do so, the app hands each cue as text, such as a
turn or a lift's name and how far it is, to the text-to-speech app set on the Android
device. Your position is not in it. Some such apps have voices that send the text to a
server, so only a voice the app declares to work offline is used, and without one
nothing is said. That declaration, and what else that app does with the text, is its
own. Speaking needs no permission.

**Attaching a file asks for no permission** — with the one exception above, and
only once it has been switched on. The picker runs in the system's own process
(the Storage Access Framework on Android, the platform file chooser elsewhere)
and hands back one file the user chose. The app never enumerates a gallery or a
directory. *Take photo* needs no permission for the camera, only the location permission
for the place, and works without it.

**Nothing else leaves the device.** There is no analytics, no crash reporting,
and no telemetry of any kind. A web build also fetches the app itself from
wherever it is hosted, which is that host's business and not this repository's. This app declares seven permissions of its own:
`INTERNET`; `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`, asked for only
when a button that needs the position is pressed (the locate button, *Use my position*,
*Navigate*, the record button, *Take photo*);
`FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_LOCATION`, which let a track recording
go on while the app is off screen and are used for nothing else;
`POST_NOTIFICATIONS`, asked for when the record button is pressed, so that the
recording's notification is shown in the notification drawer; and
`ACCESS_MEDIA_LOCATION`, asked for only when *Read where a photo was taken* is
switched on in settings. The two location permissions are both declared so that
the system dialog can offer the choice between an exact and an approximate
position; the app works either way. The two foreground-service ones are not
shown in any dialog, since Android grants them at install; they do not give the
app the position, and a location service started without the location
permission has nothing to read (Android 14 and later refuse to start one at
all). The notification one is used for that one notification and no other,
and refusing it hides the notification from the drawer without stopping the
recording: Android still lists it among the running apps in the quick
settings. The media
one is granted to nobody until it is asked for, and the app works without it — a
photograph simply attaches without the place it was taken.

**Seven is also what the installed APK declares**, which is the list Android
shows you, and it stays seven on purpose. Libraries merge their own permissions
into the manifest, and androidx `work-runtime` merged in five: `WAKE_LOCK`,
`ACCESS_NETWORK_STATE`, `RECEIVE_BOOT_COMPLETED`, `FOREGROUND_SERVICE`, and a
signature-level one androidx `core` generates. It arrives with the home-screen
widget's plugin and nothing here ever schedules background work, so four of them
are taken back out in `android/app/src/main/AndroidManifest.xml`, and WorkManager
is kept from starting itself along with them; `FOREGROUND_SERVICE` stays, as the
app's own. The app runs a foreground service only while a track is being
recorded, does not start at boot, and does not hold a wake lock.

The Android build also links **no Google Play Services code at all**. Positioning
goes through Android's own `LocationManager`, using a copy of the `geolocator`
Android plugin with the Play Services client removed
(`third_party/geolocator_android`). It is checkable rather than a claim: the
release APK's dex holds no reference to `com/google/android/gms`, and the
resolved Gradle runtime classpath names no `play-services` artifact.

**SQLite is compiled from source during the build** rather than downloaded as a
ready-made library: the unmodified amalgamation from sqlite.org lives in
`third_party/sqlite3`, with its hashes recorded beside it, and CI fails a build
that fetches a prebuilt one. So no native library enters the app that was not
built from source in this repository.

## What happens after a report

I will confirm what you found, or explain why I think it does not hold. If it
does, the fix goes out in a release and the advisory says what was wrong and
which versions were affected. Tell me how you would like to be credited, or that
you would rather not be — either is fine, and neither is a condition.
