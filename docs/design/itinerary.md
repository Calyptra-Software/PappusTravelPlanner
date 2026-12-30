# Itinerary: items, groups, decisions, times

Design notes moved out of [`AGENTS.md`](../../AGENTS.md) so they are read when the work needs them rather than every session. They were written as one document: an "above" or "below" may point into another file in this directory. Read this for the timeline, groups and decisions, drag/move/copy, "you are here", planned/actual times, overnight entries, transport modes.

- **Single `ItineraryItems` table** holds both places and transport legs, discriminated by
  `ItemKind`; kind-specific columns are nullable. This lets a day read as one ordered timeline
  (place → transport → place). Items are ordered by `date` → `sortOrder` → `startMinutes`.
- **Item groups** (`ItemGroups`, with `ItineraryItems.groupId`) bundle adjacent items — e.g.
  a train journey of several legs sharing one ticket — so a single cost covers them all. A
  `Cost` attaches to exactly one of an item (`itemId`), a group (`groupId`), or the trip
  (`tripId`); the stats engine only sees one row per cost, so grouping never affects the maths.
  `groupId` on items is `setNull` on group delete (dissolving a group keeps its items); a
  group's costs are re-pointed onto its first member before the group is deleted so the expense
  survives. Grouping ops live in `GroupDao`.
- **Alternatives** (`AlternativeSets` / `Alternatives`, with `ItineraryItems.alternativeId`) are
  a second, orthogonal axis of bundling: a set is one decision on one day ("what do we do on
  Saturday afternoon?"), holding two or more branches — competing versions of that stretch of
  the day — of which exactly one is `chosen`. There is deliberately no "actually happened" flag
  beside it: the chosen branch is what the trip counts, so settling a decision after the fact is
  just choosing what you did (v18 dropped the `decided` column that tried to say more).
  A group means "these share a ticket", a branch means
  "these are one option"; a group never straddles two branches (`GroupDao.groupItems` throws).
  An item is either *loose* (`alternativeId` null — the ordinary case) or in exactly one branch.
  A set occupies **one slot** in its day: `AlternativeSets.date`/`sortOrder` share an ordering
  space with the day's loose items, while a branch item's `sortOrder` orders it within its
  branch. Deleting a branch **deletes its items** (cascade — unlike dissolving a group, which
  frees them), and a set left with one branch is flattened back into the day. Ops live in
  `AlternativeDao`.
- **A decision can be a stretch of a run** (`AlternativeSets.groupId`, v46,
  `AlternativeDao.createSetInRun`): a ski day keeps one pass while one descent has a variant.
  Before this, a variant meant the whole run as an option, so two independent variants in one
  day took four options, each repeating the shared part. The set holds one slot among the
  run's members (`RunSlot`, `GroupDao.runSlots`); its options' entries carry no `groupId`.
  **One level only**: the run sits loose on its day, and an option inside a run holds no
  groups, since the run's ticket covers it (`groupItems`, `moveGroup`/`copyGroup` and
  `createSetFromItem` throw; `insertJourney`, `replaceJourneyLegs` and `rewriteRoute` bundle
  nothing there). So the live rule is unchanged: an entry counts when loose or in a chosen
  option. **A run keeps at least one member entry**: a stretch never takes the whole run, and
  when the last member leaves, the decisions stay on the day and the ticket and its files go
  to the trip, since on an entry of one option they would count or not depending on the choice.
  That keeps every reader that asks a run's members whether its ticket counts right, an older
  app reading a `.tpt` among them, so `groupLocalId` was added without a format bump: such an
  app shows the decision beside the run and counts the same money. Dissolving the run leaves
  the decision on the day; deleting it deletes the decision; keeping one option hands its
  entries back to the run. The band draws it as a member (`GroupBlock.members`, with the card
  a decision on the day gets), it drags among the members like an entry, and wherever the run
  is read flat (`itemsInDayOrder`, the now-mark, a track's path, the journey screen and its
  navigation) it reads as its chosen option, or as the option a track import picks. A held
  run is not offered to an option where it would nest two levels deep (`_heldFor`).
  It is made from the unit it applies to: a stretch of several entries from the run's label
  (*Alternatives for a stretch…*, `run_stretch_sheet.dart`, picked by tapping its two ends),
  a single entry from that entry's form (*Only for this entry*, beside *For the whole group*,
  the older act, which is gone once the run holds a decision). The sheet states the DAO's
  refusals (`stretchProblem`) before the button rather than after it. A route planned into
  one of its options fills the gap between the run's entries around it, and a saved route
  opened again stops at it (`route-planner.md`).
- The timeline renders a day as a list of **blocks** (`features/itinerary/day_blocks.dart`,
  pure): an `ItemBlock` (a loose item), a `GroupBlock` (a whole run), or a `DecisionBlock` (a
  whole set). A decision draws as
  an `AlternativeCard` — a `PageView` **swiped** between options, which only *browses*;
  choosing is the explicit button, so looking at an option never moves the trip's money. The
  indicator row under it carries every option's price (the comparison a pager otherwise hides).
  Dragging in a day reorders blocks (writing `ItineraryItems.sortOrder` *and*
  `AlternativeSets.sortOrder`); dragging inside a card reorders that option's blocks, and
  dragging inside a run reorders that run's members. An option is built from the same
  `buildItemBlocks` a day's loose entries are, so a run reads and drags the same way in either.
- **A run is one slot, and a slot is not one sort order.** A group of entries sharing a ticket
  is a single thing to the plan, so it is a single block: it drags as one, and no drag can put
  something in the middle of it or pull a leg out — the two acts that cross a boundary stay the
  explicit move/copy. Its members are a `ReorderableListView` of their own inside the band
  (`GroupRunTile`), the same arrangement a decision has: a card that moves as a unit in the day,
  holding a list that reorders within itself. Before this each member was its own slot, so a run
  could be dragged apart, and the halves went on claiming to be one group — each drawing the
  band and printing the shared ticket. The renumbering therefore walks a **running counter**
  rather than writing each block's index (`_onReorder`), since a run of three legs is one block
  holding three ordinary items; and reordering *within* a run hands the run's own sort orders
  back out in the new order, so rearranging it can never walk it out of its place in the day.
  `buildItemBlocks` collects a run by `groupId` rather than by adjacency: nothing can split one
  any more, but a database written before this could hold one that a drag had split, and closing
  the gap is better than drawing it as two.
- **Drag reorders *within* a list; move/copy crosses between them.** A day and an option are
  two separate `ReorderableListView`s, and a decision is one index in its day, so no drag can
  express "into that option" — nor should one, since landing in an unchosen option takes an
  entry's money out of the trip's totals, and this app's rule is that gestures browse while
  buttons commit. Crossing a boundary is therefore two explicit steps: the item sheet's
  **Move to… / Copy to…** picks the entry up into `itemClipboardProvider`
  (`features/itinerary/application/item_clipboard.dart` — a `HeldItem`, autoDispose so leaving
  the trip screen drops the hold rather than leaving an invisible pending move); the day's and
  each option's add-row then grows a `PutDownChip`, so the destination names itself by being
  the place you navigated to. The held entry stays visible, dimmed (`TimelineTile.held`), under
  a `_HoldingBar`. `ItineraryDao.moveItem` / `duplicateItem` do the writing, appending to the
  end of the destination (finer placement is the drag's job again). Two rules there: a moved
  entry **leaves its group** (a group is one contiguous run inside one day or option), and a
  **copy takes the plan, not the money** — a cost records a payment that happened once, and
  duplicating it would silently invent money inside the settle-up. The clipboard's `Held` is a
  sealed type: a `HeldItem` *or* a `HeldGroup`, so a whole shared-ticket run rides along too —
  dimmed member-by-member (`isHeldItem`), landing via
  `GroupDao.moveGroup` (members travel together, still grouped, the shared cost riding along
  since it hangs off the surviving group) / `copyGroup` (a fresh bundle, no costs). The copy
  fields live once, in `copyItemPlan` (`data/database/item_copy.dart`), shared by every
  duplicate so a new column reaches them all at once. A leg copied onto **its own day**
  keeps its `sourceTripId` and stays refreshable, since it is the same train; a duplicated
  option always is, and a group copied into a decision usually. Onto another day it drops
  it, as moving a trip does: a refresh would read the old day's run onto the new one. A
  *move* onto another day (`movedOnto`, used by `moveItem`, `moveGroup` and `moveTrip`) also
  drops the actual times and the delays at the stops, since they are that day's too; a copy
  keeps them, as a starting point the user can overwrite.
- **What is done to a whole run is done on the run's label** — the ⋮ menu on the group band
  (`_GroupMenu` in `widgets/timeline_tile.dart`): *Rename group*, *Attachments*,
  *Color on the map…*, *Move group to…*, *Copy group to…*, *Ungroup*, *Delete group*. The
  unit an act applies to is the unit it is offered on, the way a decision's acts sit on the
  decision card; a member's edit form is where that *entry* is changed, and it cannot name
  the run standing above it. So all of them live here **only**, and the grouping section
  of a member's sheet keeps just what is about that entry's own membership — group with
  next, remove from group. The name and the dissolving were the last two to move: both act
  on the run, yet were reached through whichever member you happened to open, which is an
  accident deciding where an act is performed from. Delete could not have
  lived there in any case, since it deletes the entry the form is editing. Ungrouping sits
  directly above deleting because it is the harmless half of the same question, and the delete
  dialog says as much in words — a way out named in a warning has to be within reach of the door
  it warns about, not two levels down in a member's form. Delete is also the act that had no path
  at all: deleting a run entry by entry dissolves the group only once one member is left, and
  `_dissolveIfDegenerate` then *rescues* the shared ticket onto that survivor, so a journey
  removed leg by leg left its fare behind on the last leg standing. `GroupDao.deleteGroup` is
  therefore the mirror image of `dissolveGroup`: the entries go, and with them the money —
  each member's own costs by cascade, the shared one with the group — since a ticket is not
  still paid for once every leg it covered is gone. Destructive, so it asks first, and the
  question says that ungrouping is the way to keep the entries.
- **A run folds under its label** (`ItemGroups.collapsed`, `GroupRunTile.collapsed`), the
  way a day folds under its header: a tap on the label hides the members behind one line
  with how many there are and when they are planned (`runSpan`, the earliest planned start
  to the latest planned end, placed through `entry_times.dart` so a run into the night ends
  on its next day). What is said about the run as a whole stays on the band: its shared
  ticket, its buttons, and its now-badge, since a folded run must not hide that the traveler
  is in it. The column existed from the grouping feature on, carried by the `.tpt`, and was
  never drawn; folding long runs (a ski day of twenty lifts) is what gave it a use. It is
  how the run is shown, so it travels with the run the way its label does: `copyGroup`,
  `duplicateAlternative` and the trip copies (`TripPlanDao`, routines included) take it,
  and a routine's folded commute stays folded on every day stamped out of it. New runs
  start open, the planner's included, so a run never hides itself before anyone looked at
  it.
- **Duplicating an *option* is in-place, not clipboard** (`AlternativeDao.duplicateAlternative`,
  the decision card's ⋮ menu): the "same as B, but…" third option. It adds an **unchosen** copy
  of the option on screen (the set already has its one chosen), cloning the option's internal
  grouping into fresh groups (a group is part of what the option *is*) but — as everywhere — not
  its costs. Moving a whole decision to another day, or flattening one option's contents out
  elsewhere, are deliberately *not* built.
- **A checklist travels by picker, not by hand** (`ChecklistDao.moveChecklist` / `copyChecklist`,
  offered from the card's overflow menu). Same two-step frame, different second step, because a
  checklist's destinations are just *the trips* — a short flat list that names itself, where an
  itinerary entry's are every day × every option. The rule that governs the money governs the
  ticks: a **copy arrives unticked** (a tick records that this was packed, on that trip), while
  a **move keeps them** — it is the same list, relocated. Copying last trip's packing list into
  the next one is what the feature is for, and a list is only reusable empty.
- **"You are here"**: a day is an ordered *list*, not a time-scaled axis (times are optional),
  so there is no offset to place a now-line at — only a slot. `features/itinerary/now_marker.dart`
  (pure) answers, for today's blocks and the current minute, either *this block is under way*
  (marked with a `NowBadge`, a red rail node, and a tinted tile) or *the line goes here* (a
  `NowLine` between two blocks, after the last block that is behind us). The same rule runs a
  second time *inside* a decision that is under way (`nowMarkerForItems` over its chosen
  option): a decision spans its option whole, so when now falls between two of that option's
  entries the day draws no line — the boundary is inside the card, and so is the line.
  Untimed entries stay
  *ahead* of the line unless something timed after them is already past — we cannot know when
  they happen, and claiming they are done is the guess that would make the mark lie. An
  **overnight** entry's end is on a later day, so `itemSpan` measures it on the entry's own
  minute line (`entry_times.dart`), past 1439, rather than letting `end < start` collapse the
  span to a moment: without that, a night train reads as finished the minute it departs, and
  the traveller sitting on it is told the journey is behind them. A decision
  is timed by its **chosen** option only. The mark is drawn *inside* the tile/card, never as an
  extra list child: the day is a `ReorderableListView` indexed by its blocks. `core/clock.dart`'s
  `nowProvider` ticks it on the minute; today's day header carries `Today · HH:mm` so a collapsed
  day still says where we are, and `TripDetailScreen` scrolls today into view on open.
- **Costs of unchosen branches are shown but never counted.** An item is *live* when it is
  loose or in the chosen branch; a cost counts when it is trip-level, on a live item, or on a
  group with a live member. The rule lives once, as a SQL predicate in `CostDao`
  (`_countsTowardTotals`), and is applied by `watchCountedCostsForTrip` (trip header + stats)
  and `watchTotalsByTrip` (overview cards); `watchCostsForTrip` stays unfiltered so the
  timeline can price every branch. Its Dart mirror for items is `features/itinerary/live_items.dart`
  (`liveItems` / `chosenBranchIds`), used by the timeline and the home widget. `computeTripStats`
  is deliberately left untouched by all this — it still sees one row per counted cost.
- **Planned vs. actual times.** An item carries two pairs: `startMinutes`/`endMinutes` are
  what was *planned* (a leg's departure/arrival), `actualStartMinutes`/`actualEndMinutes`
  what really happened. Both are optional and each end is compared with its own counterpart,
  so a leg that left late but has not landed yet runs from its actual departure to its
  planned arrival. What is *shown* is decided once, in the pure
  `features/itinerary/time_marks.dart` (`timeMarks`): the **planned** range, each end
  carrying its miss as a signed `(+15)` / `(−5)` (`formatSignedMinutes`; red late, green
  early or on time). The actual time itself is never printed — plan plus delta already says
  it, and the plan is what the day is judged against. Two renderers paint that one rule:
  `widgets/item_times.dart` (colored spans) and the home widget (see below). An actual time
  outranks its planned one in `now_marker.dart`, though: "you are here" is a claim about the
  day as it is going.
- **An entry ends on a day of its own** (`ItineraryItems.endDayOffset`, v40): how many days
  after its `date` the end falls, so a night train is 1 and a journey through two nights 2.
  It replaced the boolean `spansNextDay`, which could say "the next day" and nothing further.
  A count and not a second date, because the entry stays anchored to the day it starts on —
  that is where it is planned, dragged and counted — and an offset travels with that day
  through every move, copy and routine rebase, where a second date would have to be moved
  beside it at each of them. **Every reader places the times through
  `features/itinerary/entry_times.dart`**, which puts all four on one minute line counted from
  midnight of the start day. Before it the same fact had three answers: the now-marker read
  the flag, the transport statistics guessed "next day" from an end before its start, and the
  `.ics` export read neither and dropped the end. An **actual** time carries no day of its
  own; it takes the day nearest its planned counterpart (`foldNear`, within ±12 h), so 00:10
  against a planned 23:55 is fifteen minutes late and not a day early. That is a heuristic,
  chosen over two more stored day counts that would each have needed a field in the form: a
  delay of twelve hours or more is read as the wrong day. An end with no plan stands on the
  end day. An end before its start **on its own line** is refused by the form rather than
  saved, and one picked there is answered by offering the next day — visibly, in the end-day
  field, and never the reverse, since a later end may still be meant for a later day. The v40
  migration and the `.tpt` importer apply the same rule (`endsBeforeStart` /
  `settledEndDayOffset`) to records written before a day could be given, which is what a
  hand-entered night train always was.
  **A later day shows what reaches into it** (`continuationsOn` in `day_blocks.dart`, drawn
  as a `ContinuationTile`): the arrival, with its delay, or "continues all day", above the
  day's own blocks and outside its `ReorderableListView`, since that list is indexed by the
  day's blocks and the entry is not one of them. A reference, not a copy: not draggable,
  carrying no costs (they are counted on the start day) and never exported twice. Live entries
  only, and a branch entry starts on its decision's day, the rule `buildDayBlocks` follows.
  "You are here" asks it too (`continuationHappening`, the clock moved onto the entry's line),
  so the morning a night train is due in says the traveler is still on it. The days an entry
  covers are part of the plan's days everywhere those are listed — the timeline,
  `routineDaysOf` / `RoutineDao.routineDays`, and what `widenToCover` is handed on an import
  — or the morning an overnight leg arrives in would be missing from a one-day trip, and a
  routine's day numbers would disagree between the timeline and the form's day field.
- **A new entry's times go on from where its list leaves off** (`lastTimeOfDay`, handed to
  the form as `latestTime` by the day's and an option's add buttons, as to *Plan route*). An
  empty planned time opens its picker on its actual counterpart, else there, else on the
  current time; an empty actual time on its planned counterpart, else on the current time,
  since it is usually entered as it happens. A connection searched from the form before it
  has a planned start departs from there too. The time and the "from" field used to come
  from different rules: the "from" was where the day leaves off, the time the clock's.
  An option with no time of its own goes on from what comes before its decision: inside a
  run the run's entries before it, then the day's blocks before the decision (or its run).
  Its *Plan route* starts from the same time.
- **A new entry's form adds the entry when something has to hang off it.** Expenses, files,
  a track and a decision all need the entry's row, which a form being filled in does not
  have. Their buttons are offered on a new entry all the same (`_newEntrySections`), and
  the first one pressed saves the form as *Add* would (`_addAndStay`) and then does what it
  says; the sheet stays open as the entry's edit form, with *Save*, delete and the full
  sections. Closing the sheet after that keeps the entry: the button committed it, as
  *Plan route* commits the form before it opens the planner. *Save* then replaces the row
  as the database holds it, not as the live list last showed it, so a decision made from
  the form a moment earlier is not undone by a stream that has not caught up. Buffering
  expenses and files in the form until *Add* would have duplicated every one of those
  editors, which write straight through the repository. Grouping, moving and copying are
  not offered there: a new entry is added at the end of its list, so it has no next entry
  to group with.
- **A leg may say which time zones its ends are in** (`fromTimeZone` / `toTimeZone`, v50),
  both or neither. The times stay wall-clock; the zones say on which clock. The connection
  import fills them in, a live-times refresh does so for a leg imported earlier, the form
  sets them by hand, and moving an end drops the ones it was opened with. The router's names
  may be another city's (`Europe/Berlin` for Stockholm), so the form calls each end by the
  leg's own name and by the zone's city only where it has none or the zone was just picked.
- **The form asks for zones only where they matter.** Most legs stay on one clock, so there
  are no fields for them: a globe button beside the planned times, and a line with both ends
  only once zones are set and the clocks differ. The question "Different time zone at the
  destination?" stands under a flight, and under an arrival earlier in the day than the
  departure, while the times are being entered, not when a saved leg is opened. The planned
  duration is always shown, because a wrong one is how a missing zone gets noticed. Zones do
  not change the times entered; they take back the "next day" the form itself suggested if
  they explain the times. One zone at both ends is not stored.
- **Zones are found by city or country in a bundled catalog** (`time_zone_catalog.dart`, built
  by `tool/build_time_zone_catalog.dart` from the IANA `zone.tab` and CLDR names), so the
  search asks no server. It knows only the cities zones are named after: Munich is not found,
  Germany is. The departure is prefilled with the zone the last leg arrived in, else the
  device's. Dart does not tell that zone's name, so `deviceTimeZone` takes one with the same
  offsets all year, preferring the trip's zones and the device's country.
- **What prints reads the wall clock, what measures reads `leg_clocks.dart`.** `item.times`
  is what stands on the clock at each end; `item.elapsed` and `item.clockShift` put both
  ends on one clock, for the statistics, the journey screen, a run's span, a ferry's
  crossing and the form's check that an end is not before its start. "You are here"
  compares with the device's clock, so there the ends become instants. In a run, each leg
  moves the clock for those after it: entries without zones are read as staying where the
  last leg arrived.
- **`endDayOffset` is −1 for a flight that lands the day before it left** (Auckland to
  Honolulu), printed as `−1`. Only a leg with zones can say so, as nothing else explains it.
  The day it lands on is not added to the plan (`daysCovered`).
- **A routine's leg is measured with today's offsets**, its days being no dates; the trip
  made from it uses its own.

## Transport modes

- **Transport modes are a user-managed table**, not a fixed enum: a leg's `ItineraryItems.mode`
  is a foreign key into `TransportModes` (setNull on delete). The `TransportMode` enum (in
  `tables.dart`) is only the *catalog of built-ins* the DB is seeded with — each value's
  `name` is the `builtinKey` stored on its seed row, giving it a localized label and a default
  icon (`transport_mode.dart`). A row's label is its `name` when set, else its `builtinKey`'s
  localized label; icons come from the curated `kTransportModeIcons` set. Built-ins seed in
  enum order so a fresh row's id is its enum index + 1 — the fact the v20 migration relies on
  to repoint legacy legs. CRUD lives in `TransportModeDao`; the sharing bundle denormalizes a
  leg's mode to its portable key (built-in key or custom name), carrying custom icons in
  `TripBundle.modeIcons`.
- **Lifts are three built-ins** (v45: `gondola`, `chairLift`, `dragLift`, appended to the
  enum), told apart the way OpenStreetMap's `aerialway` values are, by how one rides: a cabin
  (gondolas and aerial tramways together), a chair, or being pulled along the snow. They wear
  the TransportGlyphs lift icons. A database from before v45 may already hold a mode the user
  made for a lift; the migration **adopts** it rather than adding a twin
  (`TransportModeDao.adoptOrAddBuiltins`): a custom mode wearing a lift glyph gains that
  built-in's `builtinKey` and keeps its id, name and icon, so every leg filed under it is filed
  under the built-in without being touched. Of several with the same glyph the one most legs
  use is taken. Identity is read off the icon only because these three icons name exactly one
  built-in each; a name is never read. A built-in nothing stands for is appended at the end of
  the list. An older app importing a `.tpt` that names one of the three takes the key for a
  custom mode's name, so it shows "gondola" rather than failing. The connection search files a
  timetable's lifts (gondola, aerial lift) under the gondola built-in and its funiculars under
  train, where both used to import with no mode.
