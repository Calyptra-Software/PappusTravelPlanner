# Route planner

Read this for the tour planner: the routing engine, the tour model, and how a planned tour
becomes itinerary entries. The connection search is a separate feature
([`transport-search.md`](transport-search.md)); the lines a tour draws are ordinary tracks
([`tracks.md`](tracks.md)).

**Status: a first planner screen exists, reached from *Plan route* under a day.** The app
therefore contacts `brouter.de`, and `overpass-api.de` and `tiles.mapterhorn.com` for ski
sections, which `SECURITY.md` says. **BRouter's operator has not been asked yet** (next
section): that has to happen before a release carrying this. FOSSGIS and Mapterhorn have
answered (*Ski runs*).

## The engine

- **The router is an interface, and BRouter is behind it.** `RouteEngine`
  (`application/route_engine.dart`) answers one question, the way through a list of
  waypoints for a `RouteProfile`, for the reason `TransportSearch` is an interface. BRouter
  was chosen over Valhalla because it answers with a height for every point of the line
  (Valhalla samples heights at an interval of their own), has profiles for hiking with a
  SAC limit, gravel and mountain bike, and exists as an offline engine reading the same
  data, which is where offline routing would come from. Valhalla on the FOSSGIS server is
  the fallback and fits behind the same interface.
- **The public BRouter server publishes no usage policy for third-party apps.** It must be
  asked for before a release that calls it (contact: the Google group
  `osm-android-bikerouting`). It logs the address and the requested coordinates for two
  weeks, which `SECURITY.md` has to say. One of two test requests on 2026-11-16 timed out.
  The server is therefore a **setting** (`routingServerProvider`, Settings → Route
  planner), an answer to both: a self-hosted server sends nothing to brouter.de. Stored in
  the preferences like the map style, never in the database or a `.tpt`. An address
  without a path gets `/brouter`, where a bare BRouter server answers; any other path is
  kept for a server behind a proxy. The planner names BRouter beside the map's own
  sources, and so do the settings' data sources, with OpenStreetMap, whose data the
  routes are computed on.
- **The web build sends no `User-Agent` to the router**
  (`BrouterRouteEngine.sendUserAgent`). brouter.de answers with
  `Access-Control-Allow-Origin: *`, but its answer to a preflight allows no headers
  (checked 2026-11-18), and setting `User-Agent` makes Firefox send one, so every request
  would fail there. The rule the tiles follow (`basemapTileHeaders`); the `Referer` names
  the page instead.
- **It is somebody else's server, so the connection search's rules apply**: the
  `User-Agent` from `buildUserAgent`, `retry: noAutomaticRetry` on every provider that
  calls it, and a request per waypoint *set*, never while one is dragged.
- **The router is asked section by section, and a run is its sections' answers joined**
  (`sectionKey`, `joinPaths`). It was one request per run at first, to ask less; but
  then a point added at the end asked again for the whole run, which grew with every
  point, and the line already known fell back to a dotted chord until the answer came.
  Now a new point asks about the one section it adds, a moved one about the two beside
  it, and the known sections stay drawn. Lengths and durations add up; the climb is
  counted again over the joined heights, so it is what one request would give.
  BRouter routes a request through via points section by section too: on 2026-11-21 a
  hike near Garmisch through one via point gave the same 399 points, 7426 m and 6345 s
  as its two sections asked apart (one route checked). A saved tour's stored line is the
  whole run's (`runKey`) and is used while the run is unchanged; changing it asks about every
  section of that run once.
- **A profile is not a transport mode.** `RouteProfile` is the question put to the router
  (road bike, gravel, mountain bike); several land on one built-in `TransportMode`, which
  is what the leg is filed under. Hiking is `foot`: the stock foot profile already prefers
  paths, and the itinerary files a hike under walking. Stored by name, so the enum's order
  is free.
- **No public engine routes pistes and lifts.** BRouter's tag table has no `aerialway` key
  and its import keeps only ways with a highway, railway, waterway or route tag (read from
  its repository, not checked against the server's data). So the app routes them itself
  (*Ski runs*, below).
- **A refusal is told apart by its status**: none is unreachable, 400 is "no way between
  these points" with the server's words kept, 429, 502, 503 and 504 say the server is busy
  (try again later), anything else is failed. BRouter answers 400 to every error of a
  search, though, so a search it stopped early is told apart by its text
  (`RouteEngineFailure.gaveUp`). Observed on brouter.de: "datafile … not found" and
  "operation killed by thread-priority-watchdog"; the timeout and memory texts are read
  from its source.
- **The second pass searches toward the destination** (`profile:pass2coefficient=1.0`).
  When all its threads are taken, BRouter kills the oldest search once it is about two
  seconds old, so on the busy public server a long section fails every time and a short
  one seldom. BRouter's default second pass is a Dijkstra search without a direction. At
  1.0 it is A* with the bound BRouter already prunes by (a meter costs at least 1), so the
  way is the same: equal length, time and cost for car, bike, hiking and mountain bike
  over 20 to 120 km (2026-12-18, one route each). Hamburg to Hoek van Holland by car was
  then answered 9 times out of 13, against none out of 6 before; the rest is the server's
  load. Hamburg to Munich by car and 500 km by bike were still killed, tried once each. Leaving the second pass out finds worse ways
  (9.3 h instead of 6.4 h with the first pass at 2.0), so it stays. BRouter has read the
  parameter since 1.6.3 at the latest.

## Ski runs

- **Pistes and lifts are routed on the device, over data from Overpass.** `SkiMode` is a
  section mode of its own, beside `RoutedMode`, because no `RouteProfile` server answers
  it. `SkiRouter` (`application/ski_router.dart`) is its interface; `OverpassSkiRouter`
  (`data/ski/`) loads an area's pistes, lifts, funiculars and their stations with one
  Overpass query
  (`skiNetworkQuery`, `out body geom`: node ids say where ways meet, coordinates come in
  the same answer) and routes with Dijkstra over `SkiGraph`. Only the area goes to the
  server, never the points.
- **An area is loaded when a ski run needs it, never ahead.** The run's points plus
  `kSkiNeededMargin` (1 km) must lie inside a loaded area; if none holds them, the points
  plus `kSkiLoadMargin` (3 km), rounded out to hundredths of a degree, are loaded, so the
  next point a few pistes on needs no second request. A run whose box, rounded as it
  would be loaded (which adds up to a kilometer), is wider than `kMaxSkiAreaMeters`
  (30 km) is refused as `tooLarge`; nearer the limit the margin shrinks to fit. Naming a
  waypoint splits such a run into runs loaded each on its own. Areas stay in memory for
  the session and, where there is a cache directory (`core/cache_files.dart`, shared with
  the run shapes), on disk for 30
  days under `<box>_<yyyymmdd>`, the age checked at each read; the system may clear that
  directory, which costs one request. On the web the answers are kept in memory instead
  (`MemoryCacheFiles`). *Reload pistes and lifts* on a ski section forgets them all.
  Parsing and building the graph run in `compute`: a large area is megabytes of JSON.
- **A run held by kept areas together loads nothing.** The planner routes section by
  section, so a tour leaves a row of overlapping areas, and a section moved or joined
  across them (a waypoint dragged or deleted) often fits in none of them alone. Before
  loading, `_kept` looks for areas that cover the needed box together
  (`SkiBox.isCoveredBy`), keeps as few as do, the fresher first, and builds one graph from
  their answers (`SkiNetwork.merged`: a way or station held twice is taken from the
  fresher). This loses nothing at the seams: with a global `[bbox]`, `out geom` gives every
  way that reaches into the box whole, every node with its coordinates (checked against
  overpass-api.de on 2026-12-14), so each way that touches the needed box is whole in an
  area that touches it. The graph is kept under the needed box; nothing is written.
- **The server is asked once at a time.** Every section that no graph in memory holds
  waits in one queue (`_turn`), and looks again when its turn comes: the area loaded
  before it may hold it. Sections were asked all at once before, each loading its own
  area, which made several requests in parallel: overpass-api.de answers 429 to more than
  a few at once from one address, shown as a busy server. A section waiting for an area
  the server refused, which would have held it, is refused with it rather than asking
  again (`_refusals`); *Retry* asks afresh.
- **Overpass is a donated server too, and an app is the case its manual warns about.** The
  10,000 queries and 1 GB a day often quoted are for one-off use: the OSM wiki divides
  them by 100 for anything that asks regularly (about 100 queries and 10 MB a day),
  counted over all of an app's users together, and the Overpass manual
  (`overpass-doc/en/preface/commons.html`) lists "setting up an app for more than just OSM
  mappers and relying on the public instances as backend" among the problematic uses, for
  which only an instance of one's own serves. overpass-api.de is FOSSGIS's and under its
  terms (`fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen`): an identifying
  `User-Agent`, at most two connections (it uses one), the OSM credit, a link to
  `openstreetmap.org/fixthemap` (*Report a map error* in the planner's credits, for every
  route since BRouter's are OSM data too, and in the data sources), an e-mail address on
  the app's site and store entries, and the recommendation not to hard-code the server.
  Read on 2026-11-22. Asked, FOSSGIS replied on 2026-11-23 that it cannot check single
  uses and that apps are to judge themselves against the terms; checked so, the app keeps
  them, the hard-coded default server being the one recommendation it follows only in part
  (it can be set). An area loaded once and kept for 30 days asks little per user, but a
  whole ski area is megabytes: 10 MB a day lasts a handful of users. No retry by itself;
  the busy failure tells the user to try later. On 2026-11-21 four of nine requests came
  back 502 ("at capacity") or timed out, so this is a real path, not a corner case. A 200
  with a `remark` containing `error` is a query cut short with partial data and is treated
  as busy, never routed over. The server is a setting (`overpassServerProvider`, Settings
  → Route planner, an address without a path gets `/api/interpreter`). It answers
  `Access-Control-Allow-Origin: *`, and the query is a form field, so a browser sends it
  without a preflight; the web build sends no `User-Agent`, as for BRouter.
- **What the graph takes from OSM** (`SkiGraph.build`):
  - A downhill piste (`piste:type=downhill`) is drawn downhill and skied that way;
    `oneway=no` makes it both ways, `-1` turns it. A connection (`piste:type=connection`)
    likewise. Pistes drawn as areas (`area=yes`) are left out.
  - On a piste, `piste:oneway` comes before `oneway`: a piste often runs on a road or track,
    whose `oneway` is the road's (in the Sella area 25 pistes carry `piste:oneway=no`, read
    2026-12-05). A piste sharing a track drawn uphill, with neither tag, stays one way
    uphill: the Città dei Sassi piste at the Sella Pass sent a run once round the Sella.
    Letting such a piste be walked the other way was tried and dropped; the map is fixed
    instead.
  - A lift is ridden from each stop to every stop above it: its two ends always, and a
    station node (`aerialway=station`) on it unless `aerialway:access` forbids getting on
    (`exit`) or off (`entry`) there, or both (`no`). A gondola or cable car also goes
    down unless `oneway=yes`, a chairlift only with `oneway=no`, a drag lift never.
    Garmisch-Classic shows why the ends always count: some lifts have no station nodes at
    all, others have them a node short of the end.
  - The lifts ridden are `kRiddenAerialways`; `mixed_lift` is filed as a gondola,
    everything dragged or conveyed as a drag lift. Zip lines and goods lifts are left out.
  - A **funicular** (`railway=funicular`) is ridden like a gondola and filed under train,
    as the connection search files one; a ski area's funicular is often missing from the
    timetables (Bourg-Saint-Maurice to Arc 1600, 2026-12-13). Two things differ from a lift.
    Its track is often several ways: Les Arcs' is a stub to the valley station, the main
    track and a passing loop. `funicularLines` joins ways that share nodes and rides
    between the two ends farthest apart along them, the shorter way round a loop, with a
    stop at each `station=funicular` node on the line. And nothing in OSM says which way a
    railway is drawn, so the first and last station on the line with an `ele` say which
    end is the top. Where they do not, `OverpassSkiRouter` asks `TerrainHeights` for the
    two ends before routing (`SkiGraph.unsettledClimbs`), and asks again before the next
    run as long as it gets no answer; meanwhile neither way counts as a ride down.
    A funicular has no `aerialway:duration`; it runs at 5 m/s, a gondola's speed. Rack
    railways are left out: they are `railway=rail` or `narrow_gauge`, not told apart from
    any other line, and usually in the timetables.
  - The map data often stops a piste a few meters short of its lift (13 of 21 lifts in
    Garmisch share a node with a piste at the bottom), so each end of a piste and each
    lift stop gets a **walk** to the nearest node of every other way within
    `kMaxWalkMeters` (150 m). Farther, the router finds no way rather than send somebody
    across a slope it knows nothing about.
- **What it weighs.** Minutes, estimated: 18 km/h down a piste, 11 km/h on a connection,
  3 km/h on foot, a lift's `aerialway:duration` (minutes, `mm:ss` or `hh:mm:ss`) or a
  typical speed for its kind, plus `kBoardingTime` (2 min) per ride. A walk weighs three
  times its minutes, so it is used only where skiing or a lift would not do. A ride
  **down** weighs three times too: from the Osterfelderkopf to the Kreuzeckbahn the
  fastest way rides the Alpspitzbahn down, and a skier came to ski. A waypoint is taken
  to mean every node within `kSnapRadiusMeters` (100 m), weighed by the walk there, or the
  nearest within 500 m. Each section is routed on its own, so a section starts from
  around its waypoint, not from the node the one before arrived at; `joinPaths` makes a
  descent running across a waypoint one again.
- **The grade is the tour's, not a section's.** `SkiMode.maxDifficulty` (the OSM grade,
  `PisteDifficulty`) is set under the chips and applies to every ski section
  (`setSkiDifficulty`): it is one skier's ability, and a grade that changed only the next
  section would look as if it changed nothing. The default takes every piste up to
  `expert` but no `freeride` route. A piste without a grade is taken.
- **A ski run is a leg per ride and per descent.** The router's path carries
  `PathSegment`s: consecutive descents are one, each ride is one, and a walk shorter than
  `kFoldWalkMeters` (200 m) or a descent shorter than `kFoldDescentMeters` (50 m) is
  folded into the descent (else the ride) beside it, so no one gets a leg for the thirty
  meters to the lift. A ride that takes in such a piece keeps its name and stations.
  A descent shorter than `kFoldTransferMeters` (150 m) between two rides is the way to
  the next lift and goes into that ride (`foldTransfers`), so the ride before keeps its
  arrival. It runs on the finished segments, once per section and again in `joinPaths`,
  since a waypoint set at the transfer splits it between two sections. Measured
  2026-11-21: in Arosa Lenzerheide each such descent up to 131 m joined two lifts at one
  station; from about 150 m on, in Garmisch too, they include short runs of their own.
  A transfer with one station name at both ends could be folded farther (Motta, 284 m),
  but that would lean on how the map names stations.
  `tourEntries` lays each segment out as a `TourLeg` with a `TourLegPart`: a lift leg is
  filed under its lift mode and titled with the lift's name, a descent under ski and
  titled with its pistes' names. Where two legs meet, the point is the user's waypoint if
  the path passes one there, else one the router chose (`TourWaypoint.byRouter`), named
  after its station when the data names one. All of a ski day's legs land in one group,
  saved expanded like every group; folding it is the user's choice.
- **A descent's notes name its grades as colors.** `PathSegment.pistes` keeps each stretch
  of a descent with its name and grade, and `pisteNote` writes them into the notes when the
  leg is saved: the color alone where every graded stretch shows one, else each run of one
  color after its pistes' names; stretches without a grade are left out. The colors are
  the Alps' (`pisteColorName`: advanced and expert both black, freeride yellow), not North
  America's, where `easy` is green. Plain text, not a styled line: notes are the user's,
  editable, and go into the PDF, the calendar and the widget without any styling. An entry
  kept on saving again keeps its notes; only a new descent is written one. The plan keeps no grades,
  so a run rebuilt from its legs has none until it is routed again.
- **A descent's title names two pistes at most.** Real descents run down many (the
  Hörnligrat in Arosa took seven names), which buried the times on the itinerary.
  `TourLegPart.title` (`descentTitle`) keeps the first `kTitledPistes` and counts the rest
  ("A, B +5"); the notes then name every piste in order, also in one color
  (`pisteNote(named: true)`). `_keptPart` compares the saved title with that title, not
  with the segment's full name, or a descent routed again would never be kept. A title
  read back from its entry is already short and stays as it is.
- **It is read back from its legs.** Each leg's `RoutePlan` keeps the grade (`ski`), what
  the leg is (`part`: `descent`, `walk` or the lift's mode) and which of its points the
  router chose (`router`). `savedTourOf` leaves those points out, so the legs join into
  one run again, and rebuilds the run's path and segments from the legs' lines (a leg of
  two points stores none unless it has heights: its ends are its line), their heights
  where every leg kept some, titles and stations. Both were missed once: a lift of two
  points lost its heights on saving, and the run was read back without any, though each
  leg showed its own. **Where the stretch begins and ends stays a waypoint**, even where
  the router chose it: a lift moved into an option of a decision begins and ends at
  stations, and with both left out it could not be opened at all. A leg is kept on
  saving again while its run runs between the same two waypoints and it is the same ride
  or descent at the same place in it (`TourLegPart.index`, part and title). An older app
  reads `ski` as no profile it knows and declines to open the tour, as for any profile it
  does not know.
- **Heights come from Mapterhorn's terrain tiles**, since Overpass data has none. Compared
  on 2026-11-22: AWS Terrain Tiles (tilezen/joerd) are frozen since 2017 at 30 m in the
  Alps (EU-DEM), and their maintainer advises against calling the bucket from a product
  and points to Mapterhorn (joerd #219, #228). Mapterhorn has 2 m in Switzerland, 1 m in
  Austria, 2 to 10 m in Italy, 30 m elsewhere; one maintainer, Cloudflare hosting, no
  published usage policy. Point services fall short for paths of thousands of points:
  Open-Meteo is 90 m and non-commercial, OpenTopoData allows 1,000 calls a day for all
  users together, and FOSSGIS asks apps not to hard-code its Valhalla `/height`.
  Asked in mapterhorn/mapterhorn#373, the maintainer pointed to the FAQ
  (`mapterhorn.com/faq`, 2026-11-23): the endpoint may be used by apps, caching and
  offline storage are fine, there is no rate limit, and a link to the attribution page
  is the credit asked for.
- **A path's tiles are fetched after it is routed, never ahead.** `TerrainTileHeights`
  loads the tiles of `kTerrainZoom` (12, about 13 m a pixel in the Alps at 512 px) that
  the path crosses, a few per ski day, and keeps them 30 days on disk as fetched (base64:
  `CacheFiles` holds text) and `kTerrainTilesInMemory` decoded. A height is blended from
  the four pixels around it; a point within half a pixel of a tile's edge takes the tile
  beyond as well (`tilesFor`). Only the PNG and WebP decoders see the bytes. The server
  is a setting (`terrainServerProvider`), an address the tiles lie under as
  `{z}/{x}/{y}.webp`: a template with braces does not survive `Uri`.
- **A ride runs straight from stop to stop.** The ground under a cable drops between
  pylons, which would draw a ride climbing and falling and count it as climb.
  `SkiGraph.find` flags the points of a ride between its stops (`SkiRoute.aloft`) and
  `levelAloft` runs their heights straight by distance. Checked once, on 2026-11-22: the
  Weisshornbahn in Arosa comes out at 1750, 2009 and 2631 m at its stations, each
  section rising straight.
- **Heights are worth less than the way.** A path whose tiles cannot be had comes
  without heights, and nothing asks again by itself; the next change to the run does.
- **A line drawn by hand gets heights too, and waits for none.** `_askHeights` asks
  `terrainHeightsProvider` (shared with the ski router, so one tile cache) for each
  straight section, with points set every `kStraightHeightStep` (20 m) along it
  (`densify`): two heights from end to end would draw a ramp over whatever lies between.
  The answer is kept under `lineKey`, never `sectionKey`, so a straight run stays
  complete without it: `routing` and the failure line read only the router's keys, and
  a tour saved before the heights came is saved without them. No heights is filed as a
  failure under the same key, not told to anyone, and asked again on retry. A straight
  leg saved with heights stores its densified line (`TrackSource.drawn`) and is read back
  under `lineRunKey`; one saved without them stores none, as before, and is asked
  again when opened.
- **Off the pistes there is only *Straight line*.** A *Ski tour* chip, a straight line
  filed under ski, was dropped before release: beside *Ski* it read as a second way to
  route skiing, and it did nothing *Straight line* does not, the mode being one tap on the
  entry. `StraightMode.transportMode` still reads a leg a development build saved so.

## The tour

- **A tour is waypoints and one mode per section, and the change of mode is pointed at.**
  `Tour` (`domain/tour.dart`) holds no rule for where to leave the car: that waypoint is
  set by the user, by the app's rule that a position is never derived.
- **A leg is a run, not a section.** `tourRuns` joins consecutive sections traveled the
  same way; a run ends where the mode changes or at a waypoint that is named or marked as
  a place, since a leg carries names only at its ends. Waypoints inside a run only shape
  the line.
- **A ferry is a leg of its own.** Every stock profile the app uses takes ferries, and the
  crossing was filed as driving or cycling, its kilometers with it. BRouter's `messages`
  (in every answer, a row per stretch of way with its tags) name it by `route=ferry`, so
  `parseBrouterResponse` divides the path into `PathSegment`s, as a ski run's are, and
  `tourEntries` lays them out; a path without a ferry has none and stays one leg. The
  points where the legs meet are the router's (`TourWaypoint.byRouter`), without a name,
  since BRouter gives none, and two ferries meeting at a pier are one leg for the same
  reason. A row whose point is not on the line leaves the path undivided.
- **A crossing has no duration until its entry has times.** BRouter times it as it times
  the profile on a road: the Elbe ferry at Glückstadt took 32 minutes by car and 15 by
  bike (2026-12-19). OSM's `duration` tag was not among the tags of the ferries looked at.
  So `PathSegment.duration` is null there, and entries behind it are untimed like those
  behind a straight line. Where the user gives the entry both planned times,
  `savedTourOf` reads the crossing from them, as a place's stay is read. Asking the router
  again about the run forgets it, and between two time zones it is off by their
  difference unless the entry says which they are.
- **Long ferries are beyond brouter.de.** Hoek van Holland to Harwich was killed by the
  watchdog on all 9 tries over six profiles, Dover to Calais on the one made, while
  Puttgarden to Rødby was answered (2026-12-19). A stretch of the Harwich line alone is
  answered, so the data has it; the likely reason is the cost a ferry is given, which makes
  the search spread far over land first. Valhalla on the FOSSGIS server gave Hoek van
  Holland to Harwich in 0.3 s, with the ferry's name and OSM's duration.
- **A waypoint marked as a place becomes an entry of its own** between the leg that
  reaches it and the one that leaves it (`tourEntries`). A name alone does not: a car park
  names the ends of two legs without being a stop in the plan.
- **Only a place has a stay** (`TourWaypoint.stayMinutes`), since the place's entry is what
  the time is spent in: it ends when the stay is over and the next leg starts then. The
  total leaves stays out (`tourTotals`): it stands beside the length and the climb and is
  the time under way. The stay is kept in the place's plan (`RoutePlan.stayMinutes`),
  because a tour without a start time has no times to read it from; where the entry has
  both planned times, they win on opening, so an end changed in the entry's form is not put
  back. An older app ignores the field, so the `.tpt` version is not bumped.
- **A pace changes how long a way takes, never which way it is** (`domain/pace.dart`). One
  per way of travel and tour, by `paceKeyOf` (a profile's name, or `ski`), for the reason
  the piste grade is one: it is one person's. A factor on the standard speeds: five
  presets from 0.7 to 1.4, or one's own from 0.5 to 2 (`Pace.of`), typed as the figure it
  is thought of in, km/h on foot and on skis, min/km running, percent by bike
  (`paceFromInput`), since a fast walker went past the top preset. Set under the chips
  like *Pistes:* and remembered on the device as the next tour's start
  (`rememberedPacesProvider`), stored as the factor. It is applied only
  where times come out, `TourLeg.durationAt` for `tourTotals` and `tourToItems`, never to
  the router's answers: those stay as answered, so changing a pace asks nobody, and a
  pace in a section key would have asked the router again for every section. On foot the
  time is DIN 33466's hiking time from the length and the climb, in place of the
  router's: BRouter gave 103 min for 6.4 km with 800 m down, the formula about 170 (one
  route). Running (`RouteProfile.run`) is timed by Scarf's equivalence, a meter of climb
  as 7.92 on the flat at 10 km/h (Scarf 2007, checked on fell running times), the
  descent counted neither way: the hiking formula scaled to a runner's flat speed would
  give 750 m an hour up. A run takes the walker's way (`routedAs`, the same BRouter
  profile and the same section key, so switching between the two asks nothing) and is
  filed under walking, as a hike is; a mode of its own would need a built-in mode and a
  migration. By bike the router's estimate is divided by the factor; whether BRouter's bike
  times are realistic is not known, so they are not replaced. On skis only a descent
  takes it, after routing, so the graph's weights and with them the way stay as they are;
  a lift, its boarding and a walk in ski boots are not the skier's speed. A drive keeps
  the router's time, which follows the speed limits, and a straight line has none.
- **A leg's plan keeps the router's duration, and the pace beside it** (`RoutePlan.pace`,
  the factor, absent for `average`). Opening a tour applies the pace once to the stored
  duration; a plan holding the paced one would be paced again. `SavedTour.paces` gives
  each way of travel in the tour its saved pace, `average` where a plan names none, so a
  tour opens with the times it was saved with whatever was set since; other ways of travel
  start at the remembered paces. An older app ignores the field, so the `.tpt` version is
  not bumped.
- **A total is given only when every leg has a figure** (`tourTotals`). A duration that
  left out the hand-drawn descent would read as the whole tour's. A ferry of unknown
  duration is the exception, because the total says so (`TourTotals.withoutFerry`, *+
  ferry*): the time on the road is worth having, and a short ferry on a long ride would
  otherwise take the whole figure away.

## Into the itinerary

- **A tour is written through `TripRepository.insertJourney`**, as a connection is:
  `tourToItems` (`data/tour_mapper.dart`) builds the rows and packs each line at the
  router's precision, so the lines arrive as `TrackSource.routed` tracks and are drawn
  dashed. The day's entries are bundled into one group by that call.
- **Times run on from a start time and stop where nothing is known**: behind a leg
  without a duration, and at midnight. A leg or a stay reaching past midnight keeps its end
  in `endDayOffset`; entries after it stay untimed and on the tour's day.
- **A tour's legs stay out of the unattended connection lookup.** A leg saved with a
  `routePlan` keeps its group out of `plannedJourneys` (`laidOutByPlanner`, see
  `transport-search.md`), or a routine's hike would be swapped for the router's walk.
- **A hand-drawn line is stored as `TrackSource.drawn`** (appended to the enum, and by
  name in a `.tpt`, which an older app reads as an import). It was stored as `routed`
  at first, which made the entry's row say "computed route" and the GPX `<src>routed`
  about a line nobody computed. It is a proposal like a routed one
  (`TrackSourceKind.isProposal`): drawn dashed, put away by a recording, and replaced when
  the tour is saved again. A line of two points without heights is not stored at all,
  since the leg's chord is the same line; with heights it is, for them.
- **A routed line is stored with its heights** (`Tracks.elevations`, see `tracks.md`),
  and its climb is counted from them by `climbOf`, not read from the router's own
  "filtered ascend". The stored line is counted again wherever it is shown, and the
  planner must not show another figure for the same line. The threshold (8 m) puts the
  one recorded route at 122 m up and 796 m down against the router's 123 and 799; it was
  checked on that route only.

## Opening a saved tour again

- **Every entry of a saved tour says what it was made from** (`ItineraryItems.routePlan`,
  v43, `data/database/route_plan.dart`): one tour id shared by the legs and the places,
  and on a leg its waypoints, its way of travel and the router's duration and length. A
  JSON column for the reason the stopovers are one. The id is the moment the tour was
  first saved and is kept when it is saved again.
- **A tour id alone is not a tour**, since a copy of an entry carries it too.
  `tourItemsAround` takes the entries with the opened entry's id that are on its day, in
  its group and option, and **connected**: each leg starts where the one before ended.
  So a duplicated leg opens as a tour of its own, and a leg moved to another day leaves
  the tour in two. That is the stretch the planner could have written in one go. **A
  decision between two entries ends the stretch too**, even where their ends meet (a hut
  turned into a choice in the middle of a walk): `rewriteRoute` numbers what it writes one
  after the other from the first slot, and would write the stretch over the decision.
- **Opening asks the router nothing.** `savedTourOf` reads each leg's routed track back
  as the answer for its run (`SavedTour.paths`), with the heights the track holds and the
  duration and length the plan kept. Only a leg whose line was removed since is asked
  about. `tourPlannerProvider` is a family keyed by the saved tour, so the controller's
  first state is the tour and no frame shows an empty planner.
- **Saving keeps the entries that stayed the same entry** (`RoutineDao.rewriteRoute`,
  `keptEntryIds`), rather than replacing them as a connection searched again does. That
  rule fits a connection, whose notes are composed from its platforms and go with the
  train; on a route the notes, actual times, photos and recordings are the user's own,
  and an edit that rewrote every entry took them all. Identity is the **waypoint's key**
  (`TourWaypoint.key`, its index in the tour as saved, kept through moves, renames and
  reorders): a place is the same while its waypoint stands, a leg while it runs between
  the same two keys, and a leg split at a point inside it (a key between its ends, or a
  point set since) keeps its row for the first half. Nothing is matched by position or
  order alone, which would hand one entry's notes to another. A kept row is **updated**
  with the plan's columns only; its planned times are rewritten only when the tour has a
  start time, and only its *routed* line is replaced, a recording on it staying. A row no
  entry keeps is deleted with the rescue `replaceJourneyLegs` gives (costs and files to
  the group). **A ferry is the exception to position**: it is the same entry while it runs
  between the same two piers (`SavedTour.ferryItems`), whatever waypoints were set or moved
  around it, since a booking is for the crossing; a run laid out anew would otherwise
  replace it with its title, notes and files. The way up to the first ferry counts as a leg
  split there, so a route saved before ferries were told apart keeps its entry. The slot,
  the group and the option are kept. A place is paired with the
  waypoint the leg before it ends at, or the first.
- **A place's name is its `location`**, as in the entry's form, and its title stays the
  user's. The planner once wrote the name as the title; such a place is still read, and
  saving the route again moves the name (`SavedTour.namedByTitle`).
- **The planner shows the names the entries carry now**: a leg's ends and a place's
  name changed in the entry's form since are read back from the rows, not from the plan,
  so saving does not put the old names back.
- **A waypoint opens as a place only when the place's entry is part of what is opened**
  (`savedTourOf`). A leg's plan marks its end as a place, but the entry may be outside (the
  route ungrouped, the place taken out of the group or turned into a decision) or deleted,
  and saving would add it again. **Legs left without the place between them part there when
  the point has no name and the way of travel stays** (`_meetAsLegs`): the planner would
  read them as one leg, and saving would delete the second.
- **A profile this version does not know cannot be opened** (`savedTourOf` answers null),
  rather than opened with a section it would save back as something else. A ferry's plan
  uses this: it names its profile in `RoutePlan.ferry` and leaves `profile` out, so an app
  from before ferries were told apart does not open the route, where it would have taken
  the last leg's line for the whole run's. The `.tpt` version is not bumped. The button then
  says so in a snack bar (`routeEditUnavailable`) instead of doing nothing.
- **The door is the run's label, beside *Show journey*** (`GroupRunTile.onEditRoute`),
  and the leg itself for a planned leg standing alone (`TimelineTile.onEditRoute`), the
  way an imported leg carries its own journey button. A route is the whole run, so it is
  offered on the unit it applies to and not inside one member's form, where it first was:
  saving there replaced the very entry the form was editing. `isPlannedLeg` decides, and a
  place of a tour opens nothing of its own. The plan rides through an ordinary edit of the
  entry's form untouched. **A leg standing loose opens its own section only**
  (`editSavedRoute`, `alone`): ungrouping a route leaves its legs connected on the day, and
  the button on one of them opened the whole route and grouped it again on saving. **A run
  with more than one stretch asks which**
  (`routeStretches`, `editRunRoute`): a decision cuts its route in two, and a run can hold
  two routes. Opening the first, as the button once did, left the rest out of reach. Each
  is named by where it runs from and to, with its entries below. **In an option of a
  decision inside a run the option's label is the door**: its entries stand loose there,
  so each leg offered the same route on its own.
- **The reversed routine turns the plan round with the line** (`reversedRoutePlan`), so
  the way back can be opened too.
- **An entry typed in by hand is given its route as a route edited again**
  (`planRouteForEntry`, *Plan route* in the entry's form). `entryAsSavedTour` makes the
  entry a saved tour of one leg keyed 0 to 1 (`legItems`), so saving keeps its row by the
  rule above: its notes, costs, files and actual times stay, a route grown into several
  legs keeps the row for the first and puts the rest in a group with it. Its ends are the
  tour's first waypoints where they have a position, the end alone not, since it would be
  a start; an end without one is set on the map, the hint asking for it by the entry's name
  for it (`nextAdoptedName`), and the points set first take keys 0 and 1 and those names.
  The name is never looked up, by the rule that a position is pointed at. The form offers
  it for an entry saved and not planned, of a way of travel the planner routes
  (`plannerModeForEntry`: on foot, by bike, car or ski, and no mode or a mode of the user's
  as a walk); a timetabled one is the connection search's. The form is saved first, so a
  note typed a moment ago stays with the entry the route keeps, and the planner starts from
  the entry as edited; a field the form refuses stops it there. The form closes once the
  route is saved, as after a search. With no point of its own yet, the map opens on the
  trip's positions, as the door under a day does, not on the whole world.

## The screen

- **A tap sets the next waypoint, and the mode chosen before the tap is the one that
  section takes** (`presentation/route_planner_screen.dart`). The chips therefore choose
  for the *next* section and change nothing already planned, which is what puts the change
  from the car to the trail at a point somebody set. A full-screen route, not a sheet, for
  the point picker's reason.
- **`TourPlannerController` asks for a run once.** Answers are kept by what was asked (the
  profile and the waypoints, `runKey`), so taking a point back and setting it again, or
  naming a point at a run's end, asks nothing twice. A refusal is kept as well and asked
  again only on *Retry*: the planner never repeats a request by itself.
- **A run still unanswered is a thin dotted chord**, not the dashed line of a route, so
  what is drawn never claims a way the router has not given. *Add to day* is disabled
  until every routed run has its answer.
- **A waypoint is moved by a tap, not by a drag.** *Move point* in the waypoint's sheet
  makes the next tap on the map (or on a line) put that waypoint there. A drag would pass
  through a hundred positions the router must not be asked about, and a marker's drag
  competes with the map's pan. The state is said in the panel for as long as it lasts,
  with *Cancel* beside it and the mode chips at rest, since a tap now means one thing.
- **A tap on a line opens the section it landed in**, not the run: `locateOnRun`
  (`tour_geometry.dart`) finds the section by where the run's shaping waypoints lie along
  the line, searched in order, and by the nearest *segment* rather than the nearest
  vertex, which on a long straight section would name its neighbor. The sheet changes
  that section's mode or sets a point into it, snapped onto the line. The line's
  `GestureDetector` takes the tap, so the map's own `onTap` does not also add a waypoint
  (a test holds this, for a line and for a waypoint).
- **A point set into an answered line keeps the answer** (`insertWaypoint`): the way
  through a point on it is the way already given, so the cache is told so and the router
  is not asked for a line it has just returned. Moving or naming the point asks as usual.
- **The order of the waypoints is changed in a list, and a waypoint keeps the mode it
  is reached by** (`Tour.reordered`). Modes belong to sections, and a section does not
  survive its ends being pulled apart, so something has to say which mode goes where:
  the summit walked up to is still walked up to wherever it comes. The first waypoint,
  reached by nothing, carries the mode it is left by; whichever waypoint ends up first
  has its own set aside. The list (`_PointsSheet`) watches the tour, so a drop is the
  change and the router is asked about the runs the new order made. The marks on the map
  are **numbered** for this: most waypoints have no name, and a row saying only a
  coordinate could not be found on the map. Each row carries its own bin; there is no
  "remove last point" button, which acted on a point the user had not pointed at.
- **The panel keeps its height whatever it says.** It sits under the map in a `Column`,
  so a panel growing by a line resizes the map and shifts it under a finger on its way
  to it. The status line has a minimum height and the hint line is always there.
- **The duration wears a clock and is written "1 h 35 min"** (`formatStayDuration`), not
  the compact "1h 35m" used elsewhere: beside two figures in meters it read as a third
  distance.
- **The elevation profile lies over the bottom of the map, switched on from the panel**,
  not in a sheet, whose scrim would hide the map it is read against, and not in the
  panel, which keeps its height. The map keeps its size too. `tourProfile` lays the legs'
  profiles end to end and leaves a **gap** as long as a leg that has no heights (a line
  drawn by hand), since a profile closed up over it would show a tour shorter than it is.
  The chart runs from the lowest point to the highest, with both written beside it and
  the length under it.
- **The profile is read point by point**: a pointer hovering over it, or a finger drawn
  across it, puts a line at that distance with the distance and height written under the
  chart, and a dark dot on the map where that point is (`LaidProfile.at`, interpolated
  between two points of the line, which lie a few meters apart). Letting go or leaving
  the chart takes both away. In a gap the line shows the distance only and the map shows
  nothing, there being no height there. The chart takes the drag, so the map does not
  pan under it. The dot is a `ValueNotifier` of its own and the profile is worked out
  once per planner state: a cursor moving redraws one marker, and the chart keeps its
  cursor only while it is handed the same profile.
- **The locate button sets a point where the device is**, the point picker's rule: a
  pointing act, taking only the reading the press waited for, and a tap on the map while
  it waits answers the question instead. It sets the next point, or puts the point being
  moved there, and centers the map. The blue mark is drawn under the tour's own marks.
- **An option of a decision has its own *Plan route***, and a new route planned from it
  is saved into that option (`insertJourney`'s `alternativeId`); its start time is
  picked from the option's own last time, else from what comes before the decision. A
  route opened again keeps the place it has.
- **In an option of a decision inside a run, a route fills a gap** (`newTourBetween`): it
  opens with its start where the option, or else the run's entry before the decision, leaves
  off, and its end where the entry after begins, routed the way either was planned. That
  is the stretch a ski day's variant replaces, and the router finds the descent between the
  two lifts with no tap. The tour has no entries yet (`SavedTour.isNew`), so saving it adds
  them, as from an empty planner. Without a position to start from it opens empty: an end
  alone would be taken for a start.
- **The tour lives with the screen** (`autoDispose`): one not added to a day is not kept.
- **A straight line leaves the entry's mode alone.** `tourToItems` writes no mode for a
  `StraightMode` leg without one, so the mode a user gives the entry afterwards (ski, for
  a ski tour) survives saving the tour again, as its notes do.
- **The *Pistes:* line takes the place of the straight-line hint** while *Ski* is
  selected, at the same height.

## Under way

- **The turns come in the router's own answer** (`timode=3`, BRouter's `voicehints`:
  `[point, command, exit, distance, angle]`, the commands as `VoiceHint.java` numbers
  them), so navigating asks nothing more than planning did. `parseBrouterResponse` reads
  them as `RouteTurn`s at their point of the line, kept on a point a skipped coordinate
  shifts; hints that are no turn (off route, a straight line, the end) are left out.
  `joinPaths` keeps each at its point of the joined line, and a leg's plan stores them by
  point of its stored line (`RoutePlan.turns`, the kind by name), which `savedTourOf`
  reads back. A plan turned round for a reversed routine drops them, a left one way being
  no right the other. A ski run's turns are its legs, and a straight line has none.
- **A routed leg saved before turns were asked for is asked again when its tour is
  opened** (`RoutePlan.turnsAsked`: a routed leg's plan writes `turns` even empty, so a
  missing key means never asked). Otherwise the stored line is kept, and with it the
  missing turns, through any number of saves: a tour planned without turns and imported
  into a version with them had a walk navigated without a single cue, while the drive
  changed since had them. The request is made on the user's opening, once, and the line
  may come back slightly different where the map changed. A reversed routine's plan reads
  as never asked, which is right: its turns would be the other way's.
- **A saved route shows where its plan has its traveler, on the journey screen.** A route
  of one leg offers *Show journey* on its tile (`offersOwnJourney`), as a route of several
  does on its label. The map places the traveler the plan expects the way it places a
  vehicle (`vehicle_progress.dart`), but a leg the planner laid out spreads its time by
  `effortAlong` (`VehicleRoute.measure`): on foot the hiking time's flat, climb and
  descent added stretch by stretch, running Scarf's rule, so the plan's walker is slower
  uphill. The marker is labeled as the plan's, not a vehicle's.
- **Where the traveler stands against it is the device's fix put on the planned line**
  (`domain/route_progress.dart`, `PlanStatus` under the journey's header): the nearest
  point of every stretch within `kOnRouteMeters` (150 m) plus the fix's accuracy, and of
  those the one the traveler is expected at nearest to now, since a path walked out and back
  passes every point twice and only the time tells the two apart. Behind is the time
  from when the plan had them there to now; the arrival is the planned end moved by as much.
  Nothing is said before the route is set off on or once arrived; off every line it says so while the route is
  under way, and without a fix it says where to switch one on. The fix is the map's
  (`deviceLocationProvider`): read, never asked for, and never stored or sent. The
  projection is a function of its own, for a navigation mode to build on.

- **An actual start moves a planned route, it does not stretch it.** How long a route takes
  follows from its way, unlike a train's timetable, which may make up a delay. Read as
  actual start to planned end, as a train is, a route begun half an hour early was walked
  slower by the plan and still arrived at the planned time. So pace, time to go and the
  distance to the plan are the plan's own (`PlannedStretch.start`, `end`), and the actual
  times only say when the traveler is under way and which of two passes they are at
  (`leaves`, `arrives`). The plan's marker is moved by the start's miss, so it shows whether
  the traveler has gone faster or slower since setting off, while the text compares with the
  plan as made. The miss is carried on to the route's later legs until an actual time says
  otherwise (`routeShifts`); a leg from elsewhere ends the carrying.
- **Navigating is a screen of its own** (`NavigationScreen`, *Navigate* on the journey of
  a planned route), for the screen on (`ScreenAwake`: Android's `FLAG_KEEP_SCREEN_ON`, a
  window flag that needs no permission and ends with the app leaving the front, rather
  than a wake lock or a dependency). The press that opens it starts the position, as the
  locate button's does. The legs are laid out as one `NavRoute` (`navLegsOf`): each
  planned leg's stored line, else its chord, with the turns its plan keeps; a ski run's
  legs give their own cues (a ride's lift and name, a descent's pistes), and the arrival
  is the last cue. The camera follows the fix at zoom 17 until the map is dragged, and a
  button follows again. The next cue is shown with its distance, *Now* within a few
  seconds of it. It does not vibrate: `HapticFeedback` is touch feedback, which Android
  plays only where it is switched on in the system settings, and did not on the first
  phone tested; the vibrator itself needs `VIBRATE`, a permission not worth a cue the
  screen already shows. A route with a leg saved before turns were asked for
  (`savedWithoutTurns`) says so in the footer, and how to get them. *Go straight on* is
  no cue: BRouter says it at every junction crossed, where nothing is to be done, and the
  first tests on the street showed little else.
- **The next cue is shown at its place on the map** (`NavCueLayer`), only the one the
  banner says, since every turn at once would crowd the map. A turn is an arrow along the
  route's own line (`turnArrowOf`), not the banner's icon: the map is north up, and a left
  turn's icon would point the wrong way for everyone not heading north. A lift, a ferry, a
  descent and the destination are no direction and are shown by their icon, and so is a
  turn around, whose way there and back lie on each other. BRouter names a roundabout
  where it is entered (`VoiceHintProcessor`, which reads the track from its end), so the
  arrow reaches farther there by the number of the exit; how far is a guess at a common
  circle's size. White with a dark edge, as the route's color is the user's choice and red
  is taken.
- **The time to go and the arrival are read off the place the traveler was followed to**
  (`NavRoute.plannedAt`, `timeLeft`), as the distance to go is, not off the one that fits
  the time best, as on the journey screen (`progressAgainstPlan`), which has no readings
  before this one to go by. On a way out and back and two hours late, that one takes the
  traveler to be on the way back already, and would say half an hour beside ten kilometers.
  The time to go is the plan's from there to the end, stays included, so it is shown before
  the planned start too. At a place with a stay (`kStayMeters`) any time of the stay is on
  plan. A leg without times, such as a ferry, leaves everything behind it untimed, so then
  no time is said.
- **What near means depends on how a leg is traveled** (`NavMode`, from the leg's
  profile, a ski run's part, or a drawn line's mode): a cue is said by the seconds it is
  away, not by meters (*Now* some 3 s ahead, at least 10 m), and the room beside the line
  is 35 m on foot, where a street beside is another way, up to 100 m on a ski run, whose
  line is one of many down a wide piste, and 1 km on a ferry, whose course the map only
  sketches. The plan's 150 m (`kOnRouteMeters`) is only the
  reach the tracker looks within.
- **Navigating asks a reading every second** (`PositionDemand.navigation`), registered
  once the mark has its first, so the permission is settled. Android's default for a
  stream without an interval is five seconds, which the first tests showed as turns said
  late; recording asks the same second, and navigating needs no foreground service, the
  screen being on.
- **The fix is followed along the route, not looked up on it each time**
  (`trackOnRoute`): of the points where the line passes nearest to the fix, within reach,
  only those about as near as the nearest (`kAlongsideMeters`, 30 m) count, and of those
  the one nearest to where the traveler was last, a step back counting double. So a path
  walked out and back, whose two ways lie a few meters apart, is followed the way it is
  traveled, and at its end the way back is taken; a stretch beside it does not win by
  being near on the route. Only passes count, not every segment's nearest point: a
  segment's end lies near a fix just past it, and won as the place nearest to the last,
  which held the traveler at a point of the line, the cue at 0 m, for 30 m beyond it. It
  needs no times, unlike `progressAgainstPlan`.
- **Leaving the route, and going the wrong way, take more than one reading**
  (`NavFollower`): off after `kOffRouteReadings` (3) readings in a row beyond the room
  and their accuracy, on again at the first within it, off at once before ever being on
  it. A reading worse than `kNavAccuracyMeters` (50 m), indoors or between tall
  buildings, is not put on the route at all: the screen says the position is too
  inaccurate rather than a turn a street off. Going back along the route by more than 6
  seconds' way says *Wrong way · Turn around*, until the traveler has gone 15 m the right
  way again; navigation knows where they came from only from the readings since it
  opened.
- **Off the route the way back is asked on a press** (*Way back*), once, from the fix to
  the point of the route nearest to it at or past the traveler's last place, never
  behind; asked as the route's first routed leg was (`navigationProfileOf`), and not
  offered on a ski run or a line drawn by hand, whose way back no router knows. The answer
  is drawn dashed and followed with its own turns until the route is reached again. No
  request is sent without the press, by the router's policy.
- **The cues are said out loud on Android, once the speaker button is pressed**
  (`Speech.kt`, `navigationVoiceProvider`): through the device's own `TextToSpeech` on a
  channel, as `ScreenAwake`, with no permission and no dependency, only `TTS_SERVICE` under
  `<queries>`, without which Android 11 and later hide the engines. Off until switched on:
  a phone that starts talking unasked is worse than one that has to be told to. The engine
  is another app, so only a voice it declares to work offline
  (`isNetworkConnectionRequired`) is used (`SECURITY.md`). Without an engine, as on a ROM
  without Google's apps, or without such a voice, the button goes off again and says why.
- **What is said is decided apart from what is shown** (`NavAnnouncer`): the banner changes
  with every reading, a voice has to say a thing once. A cue is said some 30 s ahead
  (`NavMode.aheadMeters`) and when it is due, 5 s ahead (`dueMeters`) rather than the
  banner's 3, as saying it takes time; one that follows too soon for its own announcement
  ahead is said with the one before it. The seconds are by the mode's usual speed, so on a
  motorway they are fewer. Leaving the route is not said again for 30 s, as at the edge of
  the room the readings go back and forth, and not after the arrival. A first reading near
  the route's end is no arrival, as on a round trip the start may be put there.
- **The spoken texts come in one language** (`navigationVoiceLanguage`), which picks the
  voice too: a translation without them is spoken to in English, rather than in English
  sentences around translated turns by a voice for neither.

## Not built, on purpose

- **Timetabled sections inside a tour** (decided 2026-11-22). A connection depends on the
  hour and is picked from several, where every other section has one answer the planner
  asks for by itself, and the router's usage policy allows a search only on a button. A
  route planned up to the stop and saved, and the connection then searched on the
  timeline, does the same with the tools that exist, without a second time model in the
  planner.

## Not built yet

- Navigating with the screen off: a foreground service (the recording's) with the next
  cue in its notification or said out loud. Its permissions are declared for the recording,
  and `SECURITY.md` says they are used for nothing else. Whether the cues are said on time
  without a wake lock is untested, and since Android 15 an app behind others gets the audio
  focus only from a foreground service.

- The door from the overview, for a route planned before there is a trip: where it is
  saved (a trip picked as for a connection, or a new routine) is still to decide.
- The boarding time a user sets, in place of `kBoardingTime` (a flat 2 min per ride, short
  for a cable car running to a timetable).
- A descent slower at the skier's own limit (a piste of the grade set under *Pistes:*), or
  by its steepness. The first moves an edge's time from `SkiGraph.build` into the search,
  where the grade is known; the second needs the heights of the whole area before routing.
  Neither changes what a saved tour stores.
- The surface and kind of way along a route, as Komoot shows them: BRouter answers each
  stretch's OSM tags in `messages` (`WayTags`: highway, surface, sac_scale), unread so far.
  Whether it gives every tag or only those its profile reads is not checked. To keep after
  reopening it has to be stored per leg. As a factor on the pace only with measured times
  behind it (recordings against the hiking time per SAC grade).
- *Edit route* from the map.
- Piste names from route relations (`route=piste`): a piste named only on its relation is
  an unnamed descent. Pistes drawn as areas are not routed over.
