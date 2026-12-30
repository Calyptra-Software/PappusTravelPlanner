# Merging copies of a trip

Read this for combining two copies of one trip that were edited on different devices. The
file such a copy travels in is the trip bundle ([`sharing.md`](sharing.md)).

**Status: a shared trip carries its history, but nothing merges yet.** `trip_merge.dart` is
the merge, `trip_entries.dart` says what a trip looks like to it, and `trip_history.dart` is
how the history is stored and sent, all in `features/sharing/merge/`.

- **The unit is a trip, passed around as whole files.** A shared database file cannot work:
  a file syncer or cloud folder keeps one version of it and drops the other, and it would
  hand over every other trip as well. Files may arrive late, twice, in any order and
  through a third person, and none of that may undo anything.
- **History is found by comparing, not recorded while editing.** Before a trip is shared or
  merged, `MergeDoc.stamp` compares it with the last known document and attributes the
  differences to this device. The alternative, a timestamp at every write, would touch
  every DAO and break silently at the first write that forgot it. The price is that all
  edits since the last stamp count as one round, which is all a merge needs.
- **No wall clock is involved.** A stamp is a Lamport counter plus the device's id, so an
  edit made in knowledge of another always wins over it, whatever the phones think the time
  is. Between two edits made without knowledge of each other the greater stamp wins:
  arbitrary, but the same on every device. These are the **conflicts** a merge reports.
  Choosing the other side is a new edit, which is why nobody is asked about it again.
- **An edited record survives its deletion.** A deleted record leaves behind which edits
  were known when it went (`removed`); one edit beyond those (`touched`) keeps it, and the
  merge says so. It leaves *only* that behind: the file goes to other people, so what
  somebody deleted must not still be readable in it. This costs strict independence of the
  merge order in one case: after a deletion that crosses edits on two other devices, a
  device can hold an older value until the copies meet again. They still end in the same
  state.
- **A record that lives brings its owners back** (`MergeType.ownersOf`): an entry edited on
  one phone needs the option that was deleted on the other. A reference a record can do
  without, like an entry's group, is dropped instead (`MergeType.detach`).
- **Fields merge independently, so what belongs together is one field.** With an entry's
  day and its option as two fields, two moves could combine into a place nobody chose. A
  leg's time zones belong to its planned times for the same reason: together they say on
  which day it arrives.
- **A field or record type this version does not know is carried along**, since it comes
  from a newer version. That is why a cleared field has to be stamped as null, not left
  out.
- **A device's name lasts one connection** (`AppDatabase.replicaId`). If two diverging
  copies stamp under the same name, different edits carry the same stamp and one is lost
  unnoticed, and a database file is copied, restored or replaced without the app noticing. A
  new name at every open cannot collide; it costs a few bytes per session that shared an
  edit.
- **Only sharing and importing write a history** (`TripHistories`, `SharingDao.shareTrip`).
  The PDF, `.ics` and `.gpx` read the trip through `exportTrip` and leave nothing behind.
  Ids across devices live in that row beside the document, not in a column of every table:
  row ids are never reused, so the mapping holds.
- **An import takes the history over**, unless this database has the trip already; then it
  is a copy of its own. A history that is malformed or contradicts the trip beside it is
  dropped and the trip imported without one, since a merge would act on it by deleting
  things. A photo that could not be read is *forgotten* (`MergeDoc.forget`), so that it does
  not reach the others as a deletion.
- **In a `.tpt` the history holds stamps, not values**, which are in the trip beside it. A
  line is represented by its hash and a photo by its id, as its bytes never change.
- **Private are** tags, everything folded away, and when a row was created. A test fails on
  a new column until somebody has decided which side it is on.
- **A day is compared as a calendar day** (`civilDay`), since the instant of its midnight
  differs between two devices in different time zones.
- `trip_merge_test.dart` plays random histories, with stale files and repeated deliveries,
  and checks that every device ends in the same, complete trip. Extend its model when a
  record type gets a rule of its own.
