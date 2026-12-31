# Merging copies of a trip

Read this for combining two copies of one trip that were edited on different devices. The
file such a copy travels in is the trip bundle ([`sharing.md`](sharing.md)).

**Status: opening a file of a trip that is here already offers to merge it**, with an
overview first and an undo after. Files are exchanged by hand or, on Linux and Windows,
through a shared folder (below). `trip_merge.dart` is the merge, `trip_entries.dart` says
what a trip looks like to it, `trip_history.dart` is how the history is stored and sent, and
`trip_tidy.dart` makes the result a valid plan, all in `features/sharing/merge/`.
`TripMergeDao` writes it into the rows.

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
- **A merge changes rows in place** (`TripMergeDao`), so that what is private stays, and
  deletes last: deletions cascade, and by then everything that stays has been moved off what
  goes. What a document does not hold (a photo's bytes, a line's points, when a row was
  created) comes from the file. A leg keeps its `sourceTripId` only while day, times, mode
  and ends are the same, or a refresh would read another ride's times onto it.
- **Edits that are fine on their own can combine into a plan the app never writes**: a
  decision with one option, a run split between a day and an option, two entries in one
  slot. `tidyTrip` settles that the way `GroupDao` and `AlternativeDao` do after a deletion.
  It works on the merged entries, before anything is written, and breaks ties by id, never
  by row: every device has to arrive at the same plan. Shared costs whose run is gone go to
  the entry that is left or else to the trip, since money must not vanish in a merge.
- **A conflict is settled before deleted records are emptied** (`MergeResult.resolve`):
  keeping an entry where it was can need the option the other side deleted.
- **The overview is the merge, not a guess at it**: `offerFor` runs the same code up to the
  writing and compares the two plans (`trip_changes.dart`). It names the trip as it is
  called here, since that says which one is about to change; a new title is one of the
  changes. Conflicts start on this side's version. A new order is not listed, nor what comes
  or goes with its owner.
- **Refusing a change is an edit that takes it back** (`trip_refusals.dart`), so it reaches
  the others with the next file, which the overview says. Leaving the copies different
  instead would have the same file ask again forever. Undo is the way to think again.
- **Changes that need each other are refused together**, and the ticks show it: a new entry
  goes with its costs, a deleted decision comes back with its options and entries, a run
  that was dissolved with its members. `TripRefusals` works on the merged plan, which is
  tidied again after. What tidying does to this side's own plan is not a change from the
  file and not listed, nor is the new day of an entry whose decision moved.
- **An undo restores rows and history, it is not an edit** (`TripMergeDao.undoMerge`). An
  edit would reach the others and take back there what they had changed. As if the file had
  never come, it can be merged again. Edits made after the merge are dropped, which the app
  asks about, but may have been shared, so the device goes on under a new name
  (`renewReplicaId`). What it needs stays in memory (`lastMergeProvider`): it holds the
  deleted photos, and is for a mistake noticed right away.
- **Not caught:** when one side moves an entry to another day and the other records its
  actual times, the times end up on the new day, where a move on one device drops them.
- **Private are** tags, everything folded away, and when a row was created. A test fails on
  a new column until somebody has decided which side it is on.
- **A day is compared as a calendar day** (`civilDay`), since the instant of its midnight
  differs between two devices in different time zones.
- `trip_merge_dao_test.dart` makes random edits through the DAOs on three databases and
  checks after every merge that the plan keeps the app's rules and that the history says
  what the rows say. `MERGE_SEEDS` and `MERGE_FIRST` (`--dart-define`) run more of them.
- `trip_merge_test.dart` plays random histories, with stale files and repeated deliveries,
  and checks that every device ends in the same, complete trip. Extend its model when a
  record type gets a rule of its own.

## Shared folders

A trip can be connected with a folder that something else keeps the same on every device.
The app knows files, not services: Syncthing, a cloud client and a USB stick all look alike,
and none of them needs code or a host in `SECURITY.md`. All of it is in
`features/sharing/folder/`, behind `FolderStore`.

- **Every device writes one file per trip and only reads the others'.** No file has two
  writers, so a syncer has nothing to resolve. A copy it puts beside a file all the same
  (`.sync-conflict-…`) is read like another device's.
- **A folder belongs to a trip, not to the app**, so that family and friends do not see each
  other's trips. Several trips can share one folder.
- **Attachments are files of their own, written once** (`pappus-photos/`). Inside the trip's
  file, every edit would transfer every photo again, once per device. One is deleted when
  this device has deleted it and no other file mentions it.
- **Changes wait until somebody has looked at them.** The banner on the trip opens the same
  overview as an imported file, with its conflicts, ticks and undo. Only what the overview
  would not list (a new order, that somebody has agreed) is merged without asking.
- **A file is written only when its content differs.** Otherwise two devices would answer
  each other forever.
- **Order of arrival is not guaranteed.** A file that cannot be read is tried again, never
  reported, since it is most likely half there. A photo that is missing is unknown, not
  deleted, and its file is looked at again until it has come.
- **A device reads its own file once per start.** It is ahead of the database after a backup
  was restored, and must not be overwritten then.
- **Ids from a file become file names here**, and anybody with access to the folder can write
  them, so only ids of the form this app makes are used (`isSafeUid`).
- **The connection is a setting of the device, not in the database**: a copied database
  would have two devices write the same file.
- **Nothing runs in the background.** The app looks at start, on return, when a trip is
  opened and once a minute while it is open; it writes shortly after an edit and before it
  closes. Deleting a trip or disconnecting leaves its files, as others may not have read
  them yet.
- **On Android the folder is a grant, not a path** (`SharedFolderBridge.kt`). *All files
  access* would allow paths, but it opens the whole storage and Google Play restricts it.
  Whoever serves the folder decides what works in it: Syncthing's folders are ordinary
  storage, while a cloud app may not offer its folders in the dialog at all. A rename cannot
  replace a file there, so a trip's file is overwritten in place, which is safe because half
  of one does not decode. A photo is renamed into place, because half of one would be taken
  for whole. A listing that is still loading counts as unreachable, never as empty.
- The bridge has no test of its own; try a change to it on a device or an emulator.
- `folder_sync_test.dart` runs several databases against a real folder.
