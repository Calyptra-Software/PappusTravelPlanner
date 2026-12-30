# Features

Pappus Travel Planner plans a trip day by day: where you go, how you get there, what each
part costs, and who travels. This page goes through that in order — what each
piece does, and, where the behavior is a decision rather than an obvious default, why it
works that way. The [README](../README.md) has the same list in a sentence each.

Everything described here happens on your device, against a single SQLite file that
belongs to you. Three things reach outside it: the connection search, which asks a routing
service about real timetables and writes the answer into your local plan, the route
planner, which sends the points you set to a routing server, and the map, which fetches
its background tiles while you look at them. None of them sends anything else about your
trip anywhere.

---

## Trips

### What is a trip and how to create one?

Adding a trip from the overview first asks what you are making: a **Trip** — "a trip on the
calendar, one day or many" — or a **Routine**, a reusable plan with no dates, described
[further down](#routines--a-plan-you-make-again). Pick *Trip* and the form opens.

A trip begins as a name, and that is the only thing it needs. Everything else is offered
rather than demanded: a **destination**, a **start** and **end date**, **notes**, an
**accent color** that marks the trip's card and its bar in the calendar, the
**Participants** coming along, and **Tags** to file it under. Any of it can be filled
in later — the same form reopens from the trip's own screen — or left out for good.

Notes, here and on every entry of the itinerary, can be formatted with **Markdown**:
`**bold**`, `*italic*`, `~~struck out~~`, `# headings`, lists with `-` or `1.`, nested by
indenting them, and `[links](https://example.org)`. Web and e-mail addresses are links by
themselves. While a note is being written, buttons below its field set these signs, and
**?** shows them all with how they look. Enter in a list starts its next entry, and Enter
on an empty one ends the list. The PDF, the calendar file and the home-screen widget show
the text without the formatting.

Dates are optional on purpose. A plan whose timing you have not settled is a trip with no
range, rather than a trip pushed into pretending it has one — put them in when you know
them, and everything dated adjusts around them.

Saving a new start date for a trip with entries asks whether they should move along: every
entry moves by the same number of days, and the connections can then be looked up for the
new dates. Moving clears the actual times recorded on the old dates; costs, ticks and files
stay. *Dates only* is for correcting the range when the entries were already right.

What hangs off a trip is the rest of this page: a **day-by-day itinerary** of places and
transport legs, the **costs** those come to and how they divide among the people on it,
and any number of **checklists**.

An afternoon out, the daily commute, and two weeks abroad are the same kind of thing with
different dates. Everything the app can do is open to all of them: the twenty-minute
errand gets the same itinerary, the same costs, and the same checklists as the two weeks
abroad, and you start planning straight away instead of first declaring what sort of thing
this is going to be. If you do want to tell a commute from a holiday,
[tags](#tags-are-your-filing) are how — in your own words, applied whenever
you feel like it, and only ever for your own sorting.

A one-day trip is simply one whose start and end fall on the same day, and the timeline
quietly drops its day headers when it is drawing a single day.

### The same trip again

*Duplicate trip…* in a trip's menu copies it onto a start date you pick: every day moves by
the same number of days, so free days stay free. The plan, participants, tags and
checklists (unticked) come along; costs, files, and the actual times and live data of the
original do not. Its connections can be looked up for the new dates
[as for a routine](#a-routines-plan-becoming-a-real-connection).

### Tags are your filing

You define the labels yourself — e.g., "walks", "bike", "ski tour", "cruise", "work", … —
and assign one or many of (e.g. "vacation" and "hiking") them to trips from the trip
form's **Tags** field.

The chip row above the overview list is where they are used and where they are kept. Tap a
chip to narrow the list to those trips, tap **All** to widen it again, and open **Manage
tags** from the same row to add one, rename it, give it a color, or delete it — a tag's
color is what makes a row of chips scannable.

They sit above the list rather than two taps deep inside a filter sheet because a filter
that is two taps deep stops being used, and then the filing that feeds it stops too.

Nothing ever *behaves* differently because of a tag. They can be renamed and deleted
freely, which is only safe because nothing hangs logic off them.

### The people you travel with

Names live in a list of their own rather than being typed afresh into every trip and every
expense. Add, rename, and remove them under **Settings → People**; a trip then picks its
participants from that list, and an expense picks its payer and the people it was for.

Mark one of them **"This is me"**, and the overview can show *my* expenses rather than
everybody's.

Renaming somebody follows them everywhere: every expense they paid is repointed, and
renaming one person onto a name that already exists merges the two. Removing somebody only
takes them off the list — expenses they paid keep naming them, because who paid is part of
what happened rather than a link that should quietly break.

### Routines — a plan you make again

A commute, a training ride, the yearly route to the cabin: keep it as a **routine** — a
plan that carries no dates of its own. Routines have their own screen and stay out of the
trip list, so something you do every week never crowds out the journeys you actually took.

Stamp one out onto a day whenever you want it on the calendar: tomorrow's commute planned
tonight, yesterday's added after the fact, any date you like. What you get is an ordinary
trip, free from then on to go however that particular day went.

Stamping one out copies the plan, the participants, the tags, and the checklists (arriving
unticked, because packing is something an occurrence does). It also copies the fare — the
one place a copy takes money with it, because a routine's cost is a *price*, "what this
ride costs", rather than a payment that happened. It arrives unpaid, and a routine's own
costs count toward no total, or the same fare would be charged twice.

A trip remembers which routine it came from: enough to ask before recording the same
routine twice on one day, and to filter the overview down to what a routine has produced.

The routine list is searched and filtered like the overview: search by text, filter by tag
or participant, sort by name or by when you made it. Statuses and date ranges are missing
because a routine has no dates. Everything except the text search is remembered.

### Finding and filtering trips

Search by text, and filter by status (upcoming / ongoing / past / undated), by tag, by
participant, by originating routine, or by date range. Sort by date, name, creation, or
total expenses. The search and filter buttons are in the main menu bar. A line above the
list says how many trips match ("12 of 40 trips"), with a button to clear the filters.
The routine list has the same line.

Every part of that except the text search is remembered across launches, so "only my
walks, newest first" survives closing the app. The text search deliberately is not: a
search is one act, which is why the app bar's close button throws it away.

The overview draws the same trips three ways, chosen from one menu in the app bar: the
**list**, a **month calendar** where each trip is a bar in its accent color spanning its
days, and a **map** of everywhere the visible trips go. Whichever you pick is remembered.

The map inherits the filter rather than having one of its own. Each trip is drawn in its
own accent, the same color as its card, so a tangle of routes still says which trip
is which. Changing the filter re-frames the map on what is left.

Tap a route or a place and the **trip** it belongs to comes up — its card, exactly as the
list draws it — and tapping that opens the trip. The unit here is the trip: with many of
them on one map, "which trip is that line" is the question, where a single trip's own map
answers the other one, about a single entry.

Where several routes lie on top of each other or run side by side — the same commute drawn
once per day you made it, or two trips sharing a stretch of road — the tap lists **all** of
them and you pick.

Places that would sit on top of each other are gathered under one pin with a count, and come
apart again as you zoom in. A gathered pin keeps the color every place under it would have
had — the trip's, here — and turns grey only where they differ; tapping it lists the trips
under it.

---

## The itinerary

### A day is an ordered list

Each day of a trip is a vertical timeline of two kinds of entry: **places** and
**transport legs** (walk, bike, ski, car, taxi, bus, train, tram, subway, ferry, flight, …),
each with optional times and notes. Days collapse and expand, and entries are reordered
by dragging.

Times are optional throughout, which is why a day is a *list* and not a scaled axis — an
entry without a time still has a place in the order.

### Transport modes

The transport modes are not a fixed list. Add, rename, re-icon, reorder, or remove them
under **Settings → Transport modes**; the built-ins are only the starting set, and a mode
you delete leaves its legs intact. Lifts have three: gondola or cable car, chairlift and drag
lift. A mode you made yourself for a lift, with one of the lift icons, became that lift mode
when the app was updated, keeping its name and its legs.

### One ticket, several legs

Adjacent entries can be **grouped** — the three trains of one journey, sharing one ticket.
A group is a single thing to the plan: it drags as a unit, it is priced once, and the
label above it is where the whole run is named, colored on the map, moved, copied,
ungrouped, or deleted.
Tapping the label folds the group away to one line saying how many entries it holds and
when, and tapping it again opens it; a folded group stays folded, also in copies of it.

### Alternatives

Plan competing options for one stretch of a day. Alternatives can, e.g., be used to plan
different connections, transport modes, or activities. The decision sits in the timeline
as a card you swipe between; each option holds its own places, legs, and costs.

You make one out of an entry you already have: open it and press **Plan alternatives**,
which turns it into a choice with that entry as the first option; the card's ⋮ menu then
offers **Add option** for the next one, and each option can be given a name of its own.

In a group, an entry's **Plan alternatives** offers two ways: **For the whole group** makes
the whole group the first option, and **Only for this entry** puts a choice in the entry's
place inside the group, which keeps its shared expenses. **Alternatives for a stretch…** in
the group's ⋮ menu does the same for several entries in a row: tap the first and the last.
A group can hold several such choices, for example two variants of a descent on a ski day.
A choice inside a group holds no groups of its own, and a group holding one cannot become
an option itself. Such a group is not searched online as a whole, since that would replace
the choice; each of its connections can still be searched on its own.

Swiping only *browses*. To settle on one, swipe to it and press **Use this option**; the
one currently in force shows a **Chosen** badge in place of that button, so a glance at the
card says which way the day is going. Choosing is deliberately its own act rather than a
side effect of swiping — an option's money counts toward the trip only while it is chosen,
and no gesture should move a budget by accident. Every option's price stays visible side by
side under the card, which is the comparison a pager otherwise hides.

Only the **chosen** option counts toward the trip's totals, its expense split, the PDF,
the calendar export, and the shared bundle. An option you considered and dropped never
inflates the budget and never leaves the app. Afterwards you either choose what you
actually did, or clear the decision away with **Keep only this option**.

### Planned versus what happened

Every entry carries two pairs of times: what was *planned*, and — once you record them —
what actually happened. The timeline keeps showing the plan, with a green or red **+/−**
on each end saying how early or late it ran. The actual time itself is never printed:
plan plus delta already says it, and the plan is what the day is judged against.

Each end is compared with its own counterpart, so a train that left late but has not
landed yet runs from its actual departure to its planned arrival.

### Across midnight

An entry can end on a later day than it starts: a night train, or a journey through several
nights. Its form has a field for the day it arrives or ends on, and suggests the next day
when the end comes before the start. The timeline marks the end with **+1** (or **+2** …),
and every later day it reaches shows it at the top: when it arrives, or that it continues all
day. A delay across midnight is read as a delay — within twelve hours of the plan, a later
time counts as late rather than as the day before.

### "You are here"

On today's plan, the entry currently under way is marked with a badge and tinted, and
where the day has got to *between* two entries a red line sits in the gap. A decision that
is under way spans its chosen option whole, and the same mark runs a second time inside
the card.

Untimed entries stay ahead of the line unless something timed after them is already past —
we cannot know when they happened, and claiming they are done is the guess that would make
the mark lie.

### Moving entries around

Dragging reorders within one list. Crossing a boundary — to another day, or into one
option of a decision — is deliberately two explicit steps: *Move to…* or *Copy to…* picks
the entry up, and the destination's add-row then offers to put it down. The held entry
stays visible, dimmed, until you place it.

A **copy takes the plan, not the money**: a cost records a payment that happened once, and
duplicating it would invent money inside the settle-up.

### What the legs add up to

The bar-chart button in a trip's app bar opens its **Statistics**, which has three tabs:
**Expenses**, **Transport**, and the **Countries** one described with the map. The
transport one counts the traveling — for each mode, how many legs used it, how much time
they came to and how far they went, most-used first — and a **Planned** / **Actual** switch
decides which times the legs and time are read from. A leg's distance is measured along
its recorded or imported line, else along its planned route, else as the straight line
between its ends, and the screen says how much of a total is straight-line. Where the
lines carry heights, a mode also shows its climb and descent. The overview's overflow
menu holds the same thing across every trip at once, as **Overall statistics**.

The overall statistics can be narrowed to some of the trips — by status, dates, tag,
routine, or participant — with the filter button in their app bar, and a line above the
tabs says how many trips are counted. The filter is separate from the overview's and starts
over each time the screen is opened. A trip counts whole or not at all, so one spanning New
Year counts toward either year with all of its costs. Countries marked by hand count only
while nothing is filtered.

A trip's own statistics can be narrowed to some of its days with the calendar button in
their app bar, and a line above the tabs says how many days are counted. An entry counts on
the day it starts, and an expense on the day of its entry or group; expenses for the whole
trip have no day, so they are left out and the expenses tab says how many. The balances are
hidden meanwhile, since debts are settled for the whole trip.

Both of the app's time axes are kept side by side — what was planned, and what was
actually recorded — so a trip's timetable can be held against the day it turned into. And
as with the money, only live entries count: an option you considered and dropped never
shows up here either.

---

## Connections from a real timetable

It asks [Transitous](https://transitous.org), a
community-run MOTIS instance built on OpenStreetMap and open timetable data from operators
around the world — local public transport, long-distance trains, buses, and more. No
account, no API key, and nothing to sign up for. **Settings → Connection search** takes the
address of another MOTIS server instead, your own for example.

### Searching

Search *from* / *to* with live stop suggestions, set a departure or an arrival time, and
compare the results by time, duration, and number of changes, with live delays where the
service publishes them.

The search options are remembered for next time and cover what actually decides whether a
connection is usable: which **means of transport** may be used, the **shortest change**
you want planned for, whether a change is timed by the **actual walk** between the stops
(OpenStreetMap) rather than by standard times, **how fast you walk** (or cycle), whether
you have a **bike** with you and whether it comes on board, whether the journey must be **step-free**, how long you
spend **getting to and from stops**, and the **most changes** to accept — down to *direct
connections only*, so a search never books you a three-minute sprint across a terminus. A
**via stop** can be required as well, with a minimum time to stay there.

Results come back as a window around what you asked for; **earlier** and **later** load the
departures either side onto the same list. Once the list reaches another day, each day's
departures are listed under their date. While results are shown, the form is folded into
a summary of the search, which you tap to change it. Tapping one opens it in full — leg by leg, with
platforms, the length of each change, and every stop the service calls at on the way. A
stop the train is *skipping* is struck through rather than given a reassuring time, because
a partially canceled train goes on publishing the planned departure for stops it will pass
straight through.

Searched from a transport entry, the form starts from what the entry says: an end already
placed on the map, or found by an earlier search, is filled in; one that only has a name
opens the stop suggestions on that name; and the planned departure is taken over.

You can also search a connection with **no trip behind it at all**, straight from the
overview — "when is the next train?" is asked long before there is a trip to hang the
answer on. Nothing is stored unless you then file the result into a trip by name.

### What an import keeps

Importing writes the journey as that day's transport legs, bundled under one shared
ticket, carrying each leg's line and train number, direction, platform, and stop list, and
handling overnight legs that arrive the next morning.

An imported journey reads back exactly the way it did in the search, so the walking
transfer between two trains stays *the change* rather than becoming another leg. It opens
on a screen of its own: a map of the journey with its stops on top, and the journey leg by
leg in a panel below that can be pulled up over the map.

### Live times

Each imported leg gets a **refresh** button that pulls its current real-time departure and
arrival and updates its stops along with its ends — one tap, one leg, never on a timer.
The result surfaces through the planned-versus-actual marks above, and says so plainly when
the service has been **canceled**.

This also works for a connection imported weeks ahead: if the timetable no longer knows it
under the reference it was imported with, it is looked up again by its train and departure
time at its station.

**Show the whole route** on a leg shows the stops its vehicle calls at before you board and
after you get off, in the journey's list and on its map along the route the vehicle takes;
the same button hides them again. A refresh keeps the stops current too.

While a journey is under way, its screen shows where each train is estimated to be, from
the timetable and the last refreshed delays: on the leg's line in the list and on the map,
in red for the one you are on. A tap on a train, or the follow button, keeps it in view.

### Asking the timetable again

A journey can be looked up again later from the sheet that shows it: the whole run from the
button at its foot, everything after a change with **Replan from here** on that change, and
a single leg from its own card. A missed connection is the middle case: the search starts
where the train in arrived, at the time it arrived (planned, or actual once recorded), and
replaces the rest of the journey while leaving the legs already traveled alone.

Either way it opens the ordinary search form, pre-filled — the question is rarely quite the
old one, and a list of departures is what a traveler picks from. The shared ticket, the
group, and the entry's place in the day all survive the swap.

### A routine's plan becoming a real connection

Stamping out a routine that contains a searched journey copies the plan first — instant,
offline, correct on its own — and *then* looks the connection up for the day it now sits
on, offering the day's actual departure to swap in. If it is not the one you want, *Adjust
search…* opens the connection search for that journey, with its ends and time filled in.

A duplicated trip, or one whose entries moved with a new start date, is offered the same.

Declining it, finding nothing, or having no signal all leave the copied plan standing. A
journey for which nothing was found says so, with the same way into the search. And
"no train" is never reported when it was "no network".

---

## Planning a route

*Plan route* under a day opens a map. Tap the start, then each further point: the app asks
a routing server for the way between them and shows the length, the climb and descent, and
how long it takes.

The chips under the map choose the way of travel for the **next** section: on foot, by
bike (also road, gravel and mountain bike), running or by car. Choosing another before a
tap changes it at that point, so a drive to the car park and the walk from there are one
route. *Pace:* under the chips sets how fast you go that way, from *leisurely* to *fast*
or as a figure of your own (*Own pace…*), for the whole route; the next route starts with
the pace you set last. On foot the time follows the hiking time of DIN 33466 (4 km/h on
the flat, 300 m up and 500 m down an hour at *average*); running counts each meter of
climb as 7.92 on the flat, at 6:00 min/km at *average*, and is filed under walking. By
bike it is the router's estimate at your pace, and on skis the descents take it while
lifts keep their own time. A drive has no pace. *Straight line* draws a straight line
between your points and leaves the way of travel to you: set it on the entry, for a ski
tour for instance, and it stays when the route is edited again.

Where the way takes a ferry, the crossing becomes a leg of its own under ferry. How long it
takes is not known, so the duration reads *+ ferry* and the legs after it get no times.
Enter the crossing's departure and arrival on its entry, and *Edit route* counts them.
Long ferries, such as Hoek van Holland to Harwich, are often not found.

*Ski* finds the way over the pistes, lifts and funiculars of a ski area: up by lift, down
by piste, and on foot for a few steps where a piste ends beside a lift; the few meters of
piste from one lift to the next count as part of the next ride. *Pistes:* under the chips
sets the hardest grade the whole route takes, all pistes unless you choose otherwise;
freeride routes only when chosen. Each lift ride and each descent becomes a leg of its
own, named after the lift or the pistes, under the gondola, chairlift, drag lift or ski
mode, a funicular under train; a descent down more than two pistes is titled with the
first two and how many more. A descent's notes give the color of its pistes: the color
alone if they all share one, else each piste with its color, and every piste by name when
the title names only some. The pistes and lifts of the area are loaded the first time a
ski section is routed there and kept for a month; *Reload pistes and lifts* on a ski
section loads them afresh. The heights of a ski route come from Mapterhorn's terrain
data, a ride running straight from station to station.

The locate button sets the next point at your position, or puts the point you are moving
there, and centers the map on it. *Plan route* is also under each option of a decision,
and plans the route into that option. In a choice inside a group, the route starts where
the option or the entry before the choice ends, and runs to where the entry after it begins.

Tap a point to name it, to add it to the plan as a place of its own, to move it (the next
tap on the map says where to) or to remove it. A place can be given a *Stay*, and the route
goes on when it is over; the duration under the map is the time under way, without stays.
Tap a line to travel that section another
way, or to add a point there. The points are numbered in the order of the route; the list
button under the map shows them in that order, where dragging one changes it and the bin
on a point removes it. A point moved this way is still reached the way it was. *Start time* gives the entries times,
running on from the durations.

*Add to day* writes one leg per way of travel, split at named points, each with its line.
Like every computed line it is drawn **dashed**, until a recording or a GPX file replaces
it; a line of a *Straight line* section is listed as drawn by hand.

The chart button under the map shows the route's **elevation profile** over the bottom of
the map. Move the pointer over it, or draw a finger across it, and a line marks that
distance with its height, and a dot shows where it is on the map. A leg drawn as a
straight line gets its heights from Mapterhorn's terrain data, like a ski route; until they
come, or where they cannot be had, it is left as a gap. A saved leg lists its line with its
climb and profile too, and the GPX export writes the heights.

*Show journey* on the route's label (or on the leg itself, for a route of one leg) shows the
route on a map with where the plan has you now, slower uphill as the times were reckoned.
With your location on, it says whether you are ahead of the plan or behind and when that
has you arrive, or that you are off the route.

*Navigate* there follows you along the route on a map that keeps the screen on: the next
turn or ferry, or on a ski day the next lift or descent, with how far it is, and how far
there is to go and how long that takes by the plan, its stays included. The map shows the
next turn as an arrow along the route, and a lift, ferry, descent or the destination by its
icon. Going back along the route it says to turn around. Off the route it says so, and *Way
back* asks the routing server once for the way to the route from where you are. A route
saved before this version has no turns; opening it with *Edit route* and saving it again
gives them.

On Android, the speaker button in *Navigate* says the cues out loud: each once ahead, with
how far it is, and once when it is due, and when you leave the route or go the wrong way.
It is off until you switch it on, and remembered. The voice is that of the text-to-speech
app set on the device, and only an offline voice is used. A device without such an app, as
one without Google's apps may be, needs one installed, such as SherpaTTS or eSpeak.

In a group that holds a choice, the journey and *Navigate* follow the chosen option.

*Plan route* in the form of a walk, ride, drive or ski entry typed in by hand saves the
form and opens the planner on that entry: its ends where they have a position, else the
map asks for them by their names, and its start time. Saving gives the entry its route and
keeps it, with its notes, actual times, photos and costs; a route that grows into several
legs puts them in a group with it.

*Edit route* on the route's label, beside *Show journey* (or on the leg itself, for a
route of one leg, or on an option's label inside a group), opens the whole route in the
planner again, as it was saved. Saving there keeps every entry that is still part of the
route, with its notes, actual times, photos, costs and recordings: a place for as long as
its point is there, however moved or renamed, and a leg for as long as it runs between the
same two points. Without a start time the entries keep their times. An entry the route no
longer has is removed, and its costs and files move to the route's group. When a choice
inside the group splits the route, or the group holds two routes, *Edit route* asks which
part to open. On a leg of an ungrouped route it opens that leg only.

The routes come from the [BRouter](https://brouter.de) server at brouter.de, which
receives the points you set. **Settings → Route planner** takes the address of another
BRouter server instead, your own for example; clearing the field, or the reset button,
goes back to brouter.de. Pistes and lifts come from the
[Overpass API](https://overpass-api.de) at overpass-api.de, which receives the area
around the points; *Piste and lift data* in the same section takes another Overpass
server. The heights of a ski route and of a straight line come from
[Mapterhorn](https://mapterhorn.com) at tiles.mapterhorn.com, which receives the map tiles
they cross; *Height data* takes another server. *Report a map error*, in the credits under
the map, leads to OpenStreetMap's page for having wrong data put right.

---

## The map

Every trip has a map, reached from the map button on the trip screen. Places appear as
pins and transport legs as lines between their ends. It opens on everything it draws,
recorded lines and photographs included.

Two things it deliberately does not do: a leg is drawn **only when both of its ends have a
position**, and nothing is drawn between one place and the next. On today, the entry that
is under way is marked.

Places on the same spot are gathered under one pin with a count and come apart again as
you zoom in. The pin keeps the color every entry under it would have had and turns grey
only where they differ; an entry that is under way still turns it red. Tapping a gathered
pin lists what it holds.

### Where the positions come from

An imported connection brings the coordinates of its stations with it, so a trip planned
through the connection search appears on the map without you doing anything.

Everything else you place yourself. Any place, and either end of any transport leg, has a
**Coordinates** field beside its name with a map button: the map opens, you tap the spot,
and *Use this point* writes it down. Tapping again moves the marker. The field then shows
what was written and can be cleared again on its own.

The connection search offers the same thing: its **From** and **To** pickers list *Choose on
map* above the search results, for an address the geocoder does not know or a spot with no
name at all. (A via stop is the exception — the routing service only accepts stations
there.)

Above that sits *Use my position*, for either end: one tap and the search starts from where
you are standing, without naming it. What arrives in the field is the coordinate itself. Only
the one reading the tap waited for is taken, so walking on does not move the search; the
receiver is released again as soon as it has answered, or when you close the picker.

Placing both ends of a leg has a side effect worth knowing: a leg you entered by hand can
then be looked up in the timetable, because the app finally knows where it starts and ends.
And moving an end that *came* from a search makes the app forget which station the search
used — it now goes by the point you chose.

### Where you are

A **locate** button sits on every map. The first press asks for the location permission,
starts the receiver, and centers the map once. The reading is drawn with its
accuracy as a circle around it. In the map picker the same button offers that reading as the
point being picked.

The button stays on: every map you open afterwards shows the mark without being asked
again, leaving the camera where it framed itself. A press while it is on centers the map on
you, and a **long press** switches it off again — after which maps open without the mark
until you press it again.

Declining, location switched off device-wide, and no receiver at all each get their own
sentence, with a button to the system screen where there is one. The position is never
stored, never exported, and never sent anywhere; leaving the map stops the receiver.

### Asking a marker what it is

Tap a pin or a transport badge and the entry behind it opens: its name, where the leg runs
from and to, its times with the same green and red `+/−` the timeline shows, any note on it,
and the coordinates themselves. A map can only draw *where* something is; everything else
about it lives in the entry. Editing is a further tap, in the same form the timeline opens.

### Giving one entry its own color

Everything on a trip's map is drawn in that trip's accent color. Each entry can be given a
color of its own.

The choice sits in two places, and it is the same choice: **Color on the map** in the
entry's own form, and the same row in the sheet a marker opens — where you can see what
you are choosing against, and the map redraws as you pick. Presets, a custom color, and a
first swatch showing the trip's own accent, which is what an entry is drawn in until you
say otherwise and what that swatch puts it back to. Colors apply to whichever line the
entry is drawn as: the GPX track when it has one, the straight segment when it has not.
*Color on the map…* in a group's menu gives all its entries one color at once; each can
still be given its own afterwards.

Nothing else changes: the timeline, the totals, the PDF and the calendar export do not read
it, and a GPX export writes each line in it. It is a choice about the entry, so it travels
with a copy and in a shared `.tpt` bundle exactly as the plan does, and a connection looked
up again keeps the color the run it replaces wore.
The entry that is **under way** is still drawn red, whatever color it carries. On the
all-trips map every line stays in its trip's accent: there, the color is what says *which
trip* a line belongs to.

### The line you actually followed

An entry draws as a straight segment between its ends, which is the best a plan can say. If you
have a **GPX** file open the leg and *Import GPX…*: the map then draws that line instead of the
straight one.

A connection imported from the search brings its own route with it: the map then draws the train
along its line and the walk around the corner, rather than a straight line between the stops.
Those are drawn **dashed**, because they are what the router computed and not what you recorded.
Importing a GPX onto the same leg shows only the imported track.

An entry often ends up carrying **several** lines: a recording that stopped and started
again arrives as one per segment, a second import adds to what is there, and a connection
brings its computed route. The form lists them one per row — the name the file gave it,
where it came from, and how far it runs — and each row has its own remove button, so you
can throw away the detour and keep the walk. *Remove all* is there from two lines up. A
line that cannot be drawn is listed too, with nothing where its length would be, which is
how you get rid of it. *Open in another app…* hands the entry's lines as a GPX file to an
app that reads GPX, such as a navigation app, or to the share sheet if none takes it.

A line that came with **heights** (a planned route, a GPX file with elevations, or a
recording on a device that reports them) shows its climb and descent in its row, with
its elevation profile underneath. The heights of a recording are the receiver's own and
noisier than those of a planned route.

Each row also says whether that line is **on the map**, and the eye beside it switches that:
by default a recording (or an import) is drawn and a route the search computed is not, and
you can overrule it either way. Hide every line of a leg and the map draws the straight segment
between its ends again.

That straight segment has a row of its own, *Straight line*, whenever both ends have
coordinates, with the same eye. Switch it off and the leg keeps its coordinates but draws
no line at all: useful when the ends are there for reference and a line across the map
would say nothing. A leg with nothing drawn is changed back from its form.

On the map, **tapping a line** says which one it is: the entry opens with its lines listed
and the one you touched marked. Where two entries run over the same ground  the tap lists
both and lets you pick.

A recording usually covers more than one entry — a walk, a bus, another walk. Import it from the
trip's ⋮ menu (or from any leg's form), tick the run of entries it covers, and the line is
divided between them. Where an entry has no coordinates, the map asks you to tap the spot where
one leg handed over to the next, and draws the division while you decide; the recording's own
ends fill in the first and last positions, so a single leg usually needs no tapping at all.
Every handover has to be pointed at. The chips under the map say which handover a tap
places; tap a chip to go back and move one you already placed. Places in the run are given coordinates as well: a place
standing between two legs is their handover, so it gets the same spot they do, and one at either
end of the run gets where the recording started or finished. Anything you had already placed
yourself is left alone.

When the recording carries **timestamps**, the import also offers each leg's actual departure
and arrival, as read from the recording; time spent standing at a change counts for neither
leg. A place between two legs gets the arrival of the one before as its start and the departure
of the one after as its end. Tap the line *… actual times from the recording* to see them. Empty fields are filled in;
a time you already entered (or the live data filled) is replaced only if you tick it. GPX
stores UTC, so pick the time zone your trip's times are in there; it starts at your device's.
A recording made on other days than the entries is pointed out. Routines take no times.

**Recording a track yourself:** the record button on the trip's map (below the location
button) records where you go, on Android also with the screen off. While it runs, a band under
the map shows the distance; *Stop recording* holds it there, to *Continue*, *Attach to
entries…* — the same division as above, with the times read in the zone your phone was in — or
discard. One recording at a time; one the app was closed in is offered again as interrupted.

The list follows **one path** through the plan: where a day forks into alternatives, it shows
a single option — the one the trip follows — with a menu on the decision's row to pick another.
Picking one there only says which option the line covered; it does not choose it for the trip,
and a row pointing at an option the trip does not follow says so.

A line is part of the plan, so it **travels with a copy** — duplicate the leg, stamp out the
routine, share the trip, and it comes along. A `.tpt` bundle carries it, which is what keeps
that export lossless.

**Getting the lines out again:** the trip's ⋮ menu has *Export lines (GPX)…*, which writes every
line the trip's entries carry into one `.gpx`, each as a track, so other apps can analyze them;
whether a line was recorded, imported or computed is noted in it. A line you have hidden is
exported too: hiding is about the map, and this is the record. Each line keeps the color the
map draws it in, which OsmAnd and Organic Maps show.

It is **not the file you imported**. Timestamps are dropped when a GPX comes in and cannot be
invented on the way out, so what you get is the geometry (to about a metre) with its heights
where it has them, the day and the mode — keep your original if you want the rest. Routines can be exported as well, without
a day, since their entries have none.

### Which countries you have been to

The statistics have a **Countries** tab: the world drawn from bundled outlines, with the
ones you have stood in filled in, and a count and list underneath. For one trip it is that
trip's countries; from the overview it is all of them.

It is counted from where an entry *stands* — a place's position, and each end of a
transport leg — and never from the line between two: a flight passes over the countries
between its ends without anybody setting foot in them, and a line on a map is not a claim
about the ground under it. The outlines are simplified, so a position on a coast can fall just
outside them; it then counts for the nearest country if that is within 3 km and clearly
nearer than any other. Further out, or between two countries, it is not counted.

The map's ⛶ button opens it on the whole screen, without the list; the same button closes
it again, as does the back button. It keeps the camera in both directions, so zooming in on
a region and coming back leaves the map where you left it.

Under the map the countries are listed by continent, each with how many of them you have been to
and the share as a percentage, plus a worldwide total. What is counted is the **195 states of
the United Nations** — its members and the two observer states. A dependency is drawn and counts
for the state that governs it. Territory that no UN state governs is drawn and can be ticked,
but counts for no country: filing it under somebody else's would be a claim this app has no
business making.

You can also **tick a country by hand**, from the overview's Countries tab — either in the
list or by tapping it on the map, which is the only way to tick a dependency, since the
list is of states. A tick counts and draws exactly like a visit worked out from a trip;
the ones your trips put there are ticked and grayed out, because the way to undo those is
to change the trip. Ticking a state fills that state and not the territories under its
flag.

Ticking by hand is also the answer to the smallest countries. The outlines are generalized,
and a country under a kilometer across, such as Vatican City, sits far enough from its own
outline that a position inside it cannot be recognized.

This map draws no tiles: everything on it is the bundled outline set, so it needs no
connection and asks nothing of anybody's servers. The outlines are Natural Earth, which is
public domain.

### Where the background comes from

The map draws [OpenStreetMap](https://www.openstreetmap.org/copyright) tiles by default. The
**layers** button on a map offers other styles: OpenTopoMap for hiking, CyclOSM for cycling,
Humanitarian, and ÖPNVKarte for public transport lines with their numbers (not in the web
version). It can also draw ski slopes and lifts (OpenSnowMap), railways
(OpenRailwayMap) or seamarks and lights (OpenSeaMap) on top of any style. The seamarks are
not a substitute for official nautical charts. The choice applies to every map, and a
source's server is contacted only once you pick it. Tiles already fetched are cached so
panning back over ground you have seen does not need to download new tiles again.

**Settings → Map → Own tile server** takes the address of another tile server, your own for
example, such as `https://tiles.example.org/{z}/{x}/{y}.png`. It then appears as one more
style, named after its host, and is picked right away; with it, no map needs the servers
above. Removing it goes back to the standard map.

---

## Photos and files

An attachment can hang on a single entry, a group, or the trip itself.

Where to add one:

- **An entry** — in its form, below the note. Only on an entry that already exists, since a
  file hangs on a row.
- **A group** — the ⋮ menu on the group's label, where everything that acts on the whole
  group already lives.
- **The trip** — a section on the trip screen, above the checklists. A section rather than a
  menu entry because the trip has no timeline row to carry a badge.

### Photo or file — the door decides

Every one of those places offers **Add photo** and **Add file** (and, on Android, **Take
photo**), and which one you use is what the attachment becomes. The app does not read the
bytes and rule on it: a train ticket saved as a `.png` is a document if that is where you
filed it.

A **photo** is scaled down and re-encoded — at most 2048 px on its long edge — with a
thumbnail beside it, so a trip's pictures stay small enough to move around. A **file** is
kept exactly as it arrived, up to 20 MB, and is never parsed: it is handed back to the
operating system unchanged when you open or share it.

**What a photo brings, and what it loses.** The position the camera recorded is lifted out
of the EXIF into a field of its own, shown in the attachment's sheet and clearable there.
Everything else EXIF can hold — the camera body, its serial number, the moment it was taken
— does not survive the re-encoding and is stored nowhere. A file added as a document keeps
its metadata, because nothing re-encodes it; that is part of what filing something as a
document means.

**On Android that position has to be switched on.** Android removes a photo's coordinates
before handing it to an app, and *Settings → Photos → Read where a photo was taken* is what
asks for permission to see them. It is off until you turn it on, and the app says so when a
photo arrives without its place. Nothing else changes: the same file chooser, and the
picture stored is still the re-encoded one, with the position in a field you can see and
clear.

Switching it back off means photos are attached without their place again, straight away.
Android itself keeps the permission until you revoke it on the app's page in the system
settings — the app cannot give it back — so the switch is offered beside that screen.

### Taking a photo

On Android, **Take photo** opens the device's camera app and attaches the picture as a
photo. If location is switched on and Pappus may use it, the photo gets the place it was
taken: the one the camera wrote into the file, or else your own position at that moment.
Pappus asks for the location permission when you press the button; without it, or with
location switched off, the photo is attached without a place. A position less exact than
100 m is not used. *Read where a photo was taken* has no effect on these photos.

The picture is kept in Pappus only, at the size any photo is stored in, and does not appear
in the device's gallery. **Share** hands out a copy.

### What an entry says it carries

An entry with attachments shows **"3 photos"** and **"2 documents"** as two counts side by
side rather than one saying "5 attachments", because they are two different acts: a
photograph is *looked at*, a document is *opened*. Tapping the first opens that entry's
photographs as a gallery; tapping the second lists its documents, and tapping one of those
opens it in whatever program on the device reads it — a PDF in the PDF viewer, a GPX file
in a navigation app. A document that is a picture opens in a gallery of its own instead.
If nothing on the device opens the file, its sheet opens and says so, with **Share** beside
it. A group's label shows the same two as bare icons — it already
carries a name, the journey button, the ⋮ and the drag handle.

The lists themselves are under two headings, *Photos* and *Documents*, each with its own
count and its own **Add** button, so which kind you are adding is chosen where that kind is
listed. Drag a row to reorder it within its heading.

Each attachment's ⋮, at the end of its row and in the gallery, offers **Rename**, **Share**
and **Delete**; a document also **Open**, and a photo **Place on map** / **Remove position**.

### The trip's photographs

The trip screen carries a band of thumbnails: every photograph of the trip, in the order
the plan puts them — the trip's own first, then day by day, a group's before those of the
entry it begins at. Tap one and the gallery opens there, each page labeled with the entry it
hangs on. The band folds away and stays folded, the way a checklist or a day does, keeping
its count in the header.

Swiping through the gallery only browses. The acts stay in the attachment's sheet behind the
⋮, and pinching to zoom locks the page, so a magnified picture cannot turn into the next one
under your finger.

### The picture on the overview card

The gallery's app bar carries an **amber star**, and the picture it is filled on is the one
the trip's card shows in the overview. Star another and the card follows; unstar it and the
card shows none. Until you say otherwise the card shows the first photograph in gallery
order. The same star appears as a mark on the strip's thumbnails.

### Photographs on the map

A photograph that carries a position is drawn on the trip's map as its thumbnail, framed in
the color of the entry it hangs on. Only a stored position puts it there: the entry's own
coordinates are never borrowed, since the entry already has a pin and the picture was not
necessarily taken at it.

Pictures that would sit on top of each other are gathered under one thumbnail with a count,
and come apart again as you zoom in. Tapping one opens its pictures in the gallery.

### Where they live, and where they go

Inside the database, not beside it — which is what keeps a copy of that one file a copy of
everything. **Settings → Database** therefore says what the file weighs and how much of it
the attachments account for. Space freed by a deletion comes back on its own.

A `.tpt` bundle carries the files themselves, which is what keeps that export lossless. The
PDF has a **Photos** section, off until you tick it, with the size printed beside the
count. Documents are not printed at all: a PDF cannot hold a PDF, and printing only the
name would be a list of files the reader does not have.

Stamping a routine out onto a day carries the **trip-level** files across — e.g., the season
ticket, the pass — and leaves an entry's own behind. Everywhere else a copy takes the plan
and not the record.

---

## Money

### Costs

Attach a cost to any place, any transport leg, a whole shared ticket, or the trip as a
whole. Each carries an amount, a currency, a category, who paid, and who it was for.
Amounts may be negative, for a refund or an income.

Each one also carries an **Already paid** tick, which separates money that has actually
changed hands from what you have so far only planned to spend. The statistics report both
sides, as an amount and a share of the trip: how much is paid, and how much is still open.

Categories are your own. There is no fixed set of "food / transport / accommodation" to
squeeze a trip into: they are a reusable list of labels, each with an icon of its choosing,
kept under **Settings → Expense categories** and shared across every trip.

Per-entry subtotals and a per-trip total, grouped by currency, are shown as you go, and the
overview can be scoped to *my* expenses.

### Your own currencies, with rates

The four built-ins (€ / US-$ / £ / CHF) are a starting list. Add, rename, re-symbol,
reorder, or remove currencies in **Settings → Currencies**, mark one as the **base**, and
give the others a rate against it (e.g., "1 USD = 0.92 EUR").

**Update rates** fetches current reference rates from [Frankfurter](https://frankfurter.dev)
for every currency it knows, only when you press it. A fetched rate shows the day it is
from; a currency Frankfurter does not know keeps the rate you gave it. When you add a
currency, the code field suggests these currencies by code or name; any other code can still
be typed.

Where a total spans several currencies and every one of them has a rate, the base-currency
equivalent appears *beside* the exact figures — `€349.90 · US$50.00 ≈ €394.90` — never in
place of them, and never from a partial set of rates. Rates start unset, and the app
declines to convert rather than guess.

### Statistics, splitting, and settling up

A per-trip statistics screen breaks spending down by category and by person — paid versus
fair share — and suggests a minimal set of payments to settle up.

This is always computed **per currency, with no conversion**: what you owe is what was
actually spent, not a figure derived from a rate you typed in.

A cost splits among the people it was for, falling back to everyone on the trip when you
have not said.

The payer can **invite** some of them: tap a name under "Paid for", or tick "Invited by …" to
invite everyone at once. An invited person pays nothing back — the payer carries their share —
and the balances say who was invited to how much.

### Recording the money handed back

A suggested payment can be booked as a **settlement** — from one person to another, no
category, no split — straight from the settle-up list or from the trip's general expenses.

It moves the two balances and nothing else. The trip's total, its expense count, and its
category breakdown stay untouched, so "paid" still means "spent on the trip" while the
settle-up list shrinks by what has already been repaid.

A settlement can be ticked as a **reimbursement from outside the group** — an employer's
allowance, an insurer's refund. It changes no balance, so nobody owes the source anything.
The statistics list what was reimbursed by each source, and each person's share, what came
back, and what they paid themselves.

---

## Checklists

Any number of named checklists per trip — e.g., a packing list, a to-do list, one per person —
with reorderable, tickable items and collapsible cards.

A checklist moves or copies to another trip from its overflow menu. A **copy arrives
unticked**, because a tick records that this was packed on *that* trip; a **move keeps the
ticks**, because it is the same list, relocated. Copying last trip's packing list into the
next one is what the feature is for, and a list is only reusable empty.

---

## Sharing and export

### A whole trip, losslessly

The share button on a trip's screen offers three ways out, of which the first is this one:
**Share trip** writes a self-contained `.tpt` bundle — handed to the Android share sheet, or
saved as a file on desktop. (The other two, **Export as PDF** and **Export to calendar**,
are described below.)

To bring one in, use **Import trip** from the overview's ⋮ menu and pick the file. On
Android you can skip that: a `.tpt` shared to Pappus, or simply opened from a file manager
or a mail attachment, goes straight into the same import.

Either way the bundle recreates the trip with its itinerary, decisions, groups, costs,
checklists, and tags. A **routine** shares just as well as a dated trip.

The format is independent of the local database's IDs, so sender and recipient need no
matching data: a currency or a transport mode the recipient does not have is created from
the bundle, and one they already have keeps their own symbol and rate. A bundle only stamps
the format version the trip actually needs, so an older copy of the app keeps reading what
it can.

This is the only export that round-trips.

#### Editing a trip together

When the file holds a trip you already have, because you imported it from the same person or
sent it to them, the app offers to **merge** it instead of importing a copy. Changes from
both sides are kept, and what one side deleted disappears, unless the other has edited it
since. Where both changed the same detail, you choose for each whether your version or the
one from the file counts. An overview shows all of it before anything happens, and you can
untick what you do not want. Once you send the trip back, that is undone for the others too.

**Undo** right after merging, or **Undo merge** in the trip's ⋮ menu until you close the
app, puts your trip back to what it was.

On Linux and Windows you do not have to send files back and forth. **Shared folder** in the
trip's ⋮ menu connects the trip with a folder you all have access to, for example with
Syncthing or a cloud client, and the others use **Open trip from folder** on the overview.
Each app then writes its changes there by itself, and tells you on the trip when others have
changed something. It looks into the folder only while it is open. The files are not
encrypted, so anyone with access to the folder can read the whole trip.

Tags, and what you have folded away, stay your own. Everyone needs a version of the app that
can merge, and copies shared with an older one cannot be merged.

### A printable PDF

Turn a trip into paper for people who do not use the app. A header with the dates, notes,
and participants is always printed; beyond that you tick which of the **itinerary**, the
**expense summary** (per-currency total, breakdown, and settlements) and the **checklists**
to include. The itinerary is drawn along a line as in the app, each connection marked with
the icon of its transport mode.

Each row says what it would print — e.g., "5 days · 18 entries" — sections this trip has nothing
for are grayed out rather than offered as a switch that yields no pages, and the choice is
remembered for next time.

### Into whatever calendar you already use

Export a trip as a standard `.ics` file: one event per place and transport leg, plus an
all-day banner for the trip itself.

Times are **floating**, so 09:30 stays 09:30 wherever the file is read. The exception is a
connection from one time zone to another: its legs are exported as fixed points in time,
which your calendar shows in its own zone. What a calendar cannot hold is dropped rather
than faked: an untimed entry becomes an all-day event, and costs ride along as readable
description text.

---

## Your data

Everything lives in **one SQLite file**. Not a proprietary container — a standard database
you can copy between devices and platforms and open with any tool that reads SQLite.

On desktop you can point the app at a database anywhere, or create a new one, and the
choice is remembered across launches. On Android and the web the file lives at a fixed
location, so there you import and export it instead. On the web the data sits in browser
storage (OPFS, falling back to IndexedDB).

There is no account, no server, and no sync. Nothing is uploaded, and nothing about your
trips leaves the device unless you export it yourself.

---

## The app itself

**Languages and theme.** English, German, and Chinese, and a light / dark / system theme, both
switchable in-app. Dates and money use locale-correct formatting, and the connection search
asks the routing service for its results in the app's language too.

**Android home-screen widget.** Your current or next trip, a countdown, and today's plan
with the same planned-time-plus-delay marks the timeline uses. Tapping a row opens that
entry.

**Offline-first.** No account, no server, no network required. The connection search, the
route planner and the map's background tiles are the only things that reach the network,
and what a search or the planner brings back becomes part of your local plan like anything
else.
