import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart';
import '../../../core/format/money_format.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/note_text.dart';
import '../../../core/widgets/text_prompt_dialog.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/tables.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/database/daos/attachment_dao.dart' show AttachmentTally;
import '../../attachments/application/attachment_providers.dart';
import '../../attachments/application/cover_providers.dart';
import '../../attachments/presentation/gallery_screen.dart';
import '../../attachments/widgets/attachments_field.dart';
import '../../costs/application/currency_providers.dart';
import '../../costs/presentation/cost_chip.dart';
import '../application/item_clipboard.dart';
import '../application/transport_mode_providers.dart';
import '../day_blocks.dart';
import '../now_marker.dart';
import '../presentation/run_stretch_sheet.dart';
import '../time_marks.dart';
import 'group_color_sheet.dart';
import 'item_times.dart';
import 'live_refresh_button.dart';
import 'now_line.dart';
import 'timeline_rail.dart';
import 'transport_mode.dart';
import '../run_span.dart';

/// A single row in the itinerary timeline. Renders as a place stop or, for
/// transport items, as a lighter connector between stops.
///
/// A row is one *entry*. The run an entry belongs to is drawn by
/// [GroupRunTile], which owns the band and hands each member its row — so
/// nothing here has to work out where a group begins or ends.
class TimelineTile extends StatelessWidget {
  const TimelineTile({
    super.key,
    required this.item,
    required this.accent,
    required this.onTap,
    required this.costs,
    required this.localeName,
    required this.onTapCost,
    this.onShowJourney,
    this.onEditRoute,
    this.dragHandle,
    this.isNow = false,
    this.nowLineMinutes,
    this.held = false,
  });

  final ItineraryItem item;
  final Color accent;
  final VoidCallback onTap;
  final List<Cost> costs;
  final String localeName;
  final ValueChanged<Cost> onTapCost;

  /// Opens this entry's journey, for an imported leg standing on its own. Null
  /// when there is no journey to read — and always null for a leg inside a run,
  /// whose journey is the run's and opens from the band above it.
  final VoidCallback? onShowJourney;

  /// Opens the route this leg was planned as, in the route planner, for a
  /// planned leg standing on its own. Inside a run the run's label has it.
  final VoidCallback? onEditRoute;
  final Widget? dragHandle;

  /// Whether this entry is under way right now.
  final bool isNow;

  /// When set, the current time (minutes since midnight): the now-line is drawn
  /// above this tile, which is the first entry of today still ahead of us.
  ///
  /// Drawn *inside* the tile rather than as a list entry of its own: the day is a
  /// `ReorderableListView` whose indices are its blocks, and an extra child would
  /// shift every one of them.
  final int? nowLineMinutes;

  /// Whether this entry is the one currently picked up, waiting to be put down
  /// somewhere else. It is dimmed rather than removed: a move that has not
  /// landed yet has changed nothing, and an entry that vanished from the day the
  /// moment you picked it up would read as deleted.
  final bool held;

  @override
  Widget build(BuildContext context) {
    final costsSection = _CostsSection(
      costs: costs,
      localeName: localeName,
      onTapCost: onTapCost,
    );
    final row = item.kind == ItemKind.transport
        ? _TransportRow(
            item: item,
            onTap: onTap,
            dragHandle: dragHandle,
            costsSection: costsSection,
            isNow: isNow,
            onShowJourney: onShowJourney,
            onEditRoute: onEditRoute,
          )
        : _PlaceRow(
            item: item,
            accent: accent,
            onTap: onTap,
            dragHandle: dragHandle,
            costsSection: costsSection,
            isNow: isNow,
          );

    final content = held ? Opacity(opacity: 0.4, child: row) : row;

    final nowLine = nowLineMinutes;
    if (nowLine == null) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NowLine(minutes: nowLine),
        content,
      ],
    );
  }
}

/// A whole group — a run of entries sharing one ticket — drawn as one unit: a
/// tinted band with the group's label above its members and the shared expense
/// below them.
///
/// The run is **one block** of the list it sits in (`GroupBlock`), so it drags
/// as one and no drag can pull a leg out of the middle of it. Its members are a
/// reorderable list of their own inside the band, which is the same arrangement
/// a decision has: a card that moves as a unit in the day, holding a list that
/// reorders within itself. Before this, each member was its own slot in the day
/// — a run could be dragged apart, and the two halves went on claiming to be one
/// group, printing the shared ticket under each of them.
class GroupRunTile extends StatelessWidget {
  const GroupRunTile({
    super.key,
    required this.groupId,
    required this.label,
    required this.items,
    required this.accent,
    required this.costsByItem,
    required this.groupCosts,
    required this.localeName,
    required this.onTapItem,
    required this.onTapCost,
    required this.onReorder,
    required this.held,
    this.decisions = const [],
    this.decisionBuilder,
    this.onShowJourney,
    this.onEditRoute,
    this.dragHandle,
    this.isNow = false,
    this.nowMinutes,
    this.nowLineMinutes,
    this.collapsed = false,
    this.onToggleCollapsed,
  });

  final int groupId;

  /// The decisions that are stretches of the run, each drawn in its slot among
  /// the members by [decisionBuilder]. Without a builder they are left out.
  final List<DecisionBlock> decisions;

  /// Draws a decision inside the run: the card a decision on the day is, with
  /// the run's own drag handle and its share of the now-mark.
  final Widget Function(
    DecisionBlock decision, {
    required Widget dragHandle,
    required bool isNow,
    int? nowLineMinutes,
  })?
  decisionBuilder;

  /// Whether the run shows only its label, with how many entries it holds and
  /// when it takes place, rather than its members. Its shared costs stay.
  final bool collapsed;

  /// Folds the run away or opens it again, from a tap on its label. Null
  /// leaves the label inert.
  final VoidCallback? onToggleCollapsed;

  /// The group's name, or null/empty for the default label.
  final String? label;

  /// The run's member entries, in order. Never empty.
  final List<ItineraryItem> items;
  final Color accent;
  final Map<int, List<Cost>> costsByItem;

  /// The run's shared expenses, drawn once under it.
  final List<Cost> groupCosts;
  final String localeName;
  final ValueChanged<ItineraryItem> onTapItem;
  final ValueChanged<Cost> onTapCost;

  /// Reorders the run's own members, entries and decisions alike, by their
  /// index within it.
  final void Function(List<DayBlock> members, int oldIndex, int newIndex)
  onReorder;

  /// What is currently picked up, so a held member (or this whole run) is drawn
  /// dimmed where it still sits.
  final Held? held;

  /// Opens the run's journey, when it has one. It belongs on the label, which is
  /// what names the run.
  final VoidCallback? onShowJourney;

  /// Opens the run in the route planner, when the planner made it. On the
  /// label for the reason the journey is: a route is the whole run, not one of
  /// its legs.
  final VoidCallback? onEditRoute;

  /// The run's handle in the list *it* is a block of.
  final Widget? dragHandle;

  /// Whether the run as a whole is under way right now.
  final bool isNow;

  /// The current minute, on today only. The run marks which of its members is
  /// under way, and — exactly as a decision does inside its card — draws the
  /// now-line *between* two of them only while the run itself is under way: the
  /// boundary is inside the band, so the line is too, and the list outside sees
  /// one block that is happening.
  final int? nowMinutes;

  /// The now-line drawn above the whole run, when the line falls on its slot.
  final int? nowLineMinutes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final now = nowMinutes;
    final members = GroupBlock(
      groupId: groupId,
      items: items,
      decisions: decisionBuilder == null ? const [] : decisions,
    ).members;
    final marker = now == null ? null : nowMarker(members, now);
    final happeningIndex = (marker != null && marker.happening)
        ? marker.index
        : -1;
    final lineIndex = (isNow && marker != null && !marker.happening)
        ? marker.index
        : -1;

    final tint = accent.withValues(alpha: isNow ? 0.10 : 0.06);
    final radius = BorderRadius.circular(12);
    final band = Container(
      decoration: BoxDecoration(color: tint, borderRadius: radius),
      // The stripe is painted over the band rather than around it: as a
      // `decoration` it would inset the members by its width and put their
      // rail off the line of the entries above and below the run.
      foregroundDecoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: isNow ? nowColor(theme) : accent, width: 3),
        ),
        borderRadius: radius,
      ),
      // One rail behind the whole band — label and shared ticket included — so
      // the line runs through the run instead of breaking at its edges.
      child: TimelineRail(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 8, 0),
              child: Row(
                children: [
                  TimelineRailIcon(
                    icon: Icons.link,
                    color: accent,
                    background: Color.alphaBlend(
                      tint,
                      theme.colorScheme.surface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // The label folds the run, the way a day's header folds the
                  // day; the buttons beside it stay buttons.
                  Expanded(
                    child: InkWell(
                      key: ValueKey('group-label-$groupId'),
                      onTap: onToggleCollapsed,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (label != null && label!.isNotEmpty)
                                        ? label!
                                        : l10n.groupDefaultLabel,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: accent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (collapsed)
                                    Text(
                                      _summary(l10n),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                ],
                              ),
                            ),
                            if (onToggleCollapsed != null)
                              Icon(
                                collapsed
                                    ? Icons.expand_more
                                    : Icons.expand_less,
                                size: 20,
                                color: theme.colorScheme.onSurfaceVariant,
                                semanticLabel: collapsed
                                    ? l10n.showEntries
                                    : l10n.hideEntries,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (isNow) ...[const NowBadge(), const SizedBox(width: 4)],
                  // The run's own files — the shared ticket. On the label for
                  // the reason its fare hangs off the group: it is one ticket
                  // for the journey, not a copy on each leg.
                  _GroupAttachmentBadge(
                    tripId: items.first.tripId,
                    groupId: groupId,
                    accent: accent,
                  ),
                  // A group of legs is a journey — the run added by one import,
                  // sharing one ticket — so the way to read it back sits on the
                  // label that says as much.
                  if (onShowJourney case final show?)
                    IconButton(
                      tooltip: l10n.journeyDetails,
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: const Icon(Icons.route),
                      color: accent,
                      onPressed: show,
                    ),
                  if (onEditRoute case final edit?)
                    IconButton(
                      tooltip: l10n.routeEdit,
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: const Icon(Icons.polyline_outlined),
                      color: accent,
                      onPressed: edit,
                    ),
                  // What is done to the run as a whole belongs on the run's own
                  // label, not inside one member's edit form: a shared-ticket
                  // journey is moved and deleted as one thing, and the label is
                  // the only place that names that thing.
                  _GroupMenu(
                    groupId: groupId,
                    tripId: items.first.tripId,
                    label: label,
                    accent: accent,
                    memberColors: [for (final item in items) item.colorValue],
                    // One level deep: a run inside an option holds no
                    // decision, and a stretch leaves a member outside it.
                    stretchMembers:
                        items.first.alternativeId == null && items.length > 1
                        ? GroupBlock(
                            groupId: groupId,
                            items: items,
                            decisions: decisions,
                          ).members
                        : null,
                  ),
                  ?dragHandle,
                ],
              ),
            ),
            // The members fold away under the label; the run's own ticket,
            // being the run's, stays.
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: collapsed
                  ? const SizedBox(width: double.infinity, height: 8)
                  : _members(theme, members, now, happeningIndex, lineIndex),
            ),
            if (groupCosts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(48, 0, 8, 10),
                child: _CostsSection(
                  costs: groupCosts,
                  localeName: localeName,
                  onTapCost: onTapCost,
                ),
              ),
          ],
        ),
      ),
    );

    final line = nowLineMinutes;
    if (line == null) return band;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NowLine(minutes: line),
        band,
      ],
    );
  }

  /// What a folded run still says: how many entries it holds and when it is
  /// planned to take place, when it has a time at all. A decision inside it
  /// counts as its chosen option.
  String _summary(AppLocalizations l10n) {
    final live = GroupBlock(
      groupId: groupId,
      items: items,
      decisions: decisions,
    ).liveItems;
    final span = runSpan(live);
    return [
      l10n.entries(live.length),
      if (span != null)
        formatTimeRange(span.start, span.end, endDayOffset: span.endDayOffset),
    ].join(' · ');
  }

  /// The run's members, reorderable within it, with the now-line between two
  /// of them while the run is under way.
  Widget _members(
    ThemeData theme,
    List<DayBlock> members,
    int? now,
    int happeningIndex,
    int lineIndex,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: members.length,
        onReorderItem: (oldIndex, newIndex) =>
            onReorder(members, oldIndex, newIndex),
        itemBuilder: (context, i) {
          final dragHandle = ReorderableDragStartListener(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(
                Icons.drag_indicator,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          );
          return switch (members[i]) {
            ItemBlock(:final item) => TimelineTile(
              key: ValueKey('item-${item.id}'),
              item: item,
              accent: accent,
              onTap: () => onTapItem(item),
              costs: costsByItem[item.id] ?? const [],
              localeName: localeName,
              onTapCost: onTapCost,
              isNow: i == happeningIndex,
              nowLineMinutes: i == lineIndex ? now : null,
              held: isHeldItem(held, item),
              dragHandle: dragHandle,
            ),
            final DecisionBlock decision => KeyedSubtree(
              key: ValueKey('set-${decision.set.id}'),
              child: decisionBuilder!(
                decision,
                dragHandle: dragHandle,
                isNow: i == happeningIndex,
                nowLineMinutes: i == lineIndex ? now : null,
              ),
            ),
            // A run holds no run.
            GroupBlock() => const SizedBox.shrink(),
          };
        },
      ),
      // Everything in the run is behind us: the line closes it off rather
      // than being dropped, the same way an option's does.
      if (lineIndex == members.length) NowLine(minutes: now!),
    ],
  );
}

/// What can be done to a whole group, on the group's own label.
///
/// Every act here is one whose *unit* is the run: its name, its color on the
/// map, where it goes, and whether it survives. Each of them was once reachable only from the grouping
/// section of one member's edit form — a place you go to change that entry, and
/// which says nothing about the run standing above it; which member you had
/// opened to rename the band or dissolve it was pure accident. Deleting a run
/// had no path at all: an entry deleted one at a time takes the group with it
/// only once it is down to its last member, and the shared ticket is rescued
/// onto whichever leg happened to be left, so a journey removed leg by leg left
/// its fare behind, attached to nothing anyone had meant to keep.
///
/// The member's form keeps exactly what is about that entry's own membership —
/// group with next, remove from group — and this menu is the only place the run
/// itself is addressed, the same shape the decision card's menu has for a set
/// and its options. *Attachments* is here by the same rule and not a second
/// time on each leg: the ticket is one ticket for the journey, exactly as the
/// fare hanging off the group is one fare.
///
/// Ungrouping sits directly above deleting because it is the harmless half of
/// the same question, and the delete dialog says so in words ("to keep the
/// entries, ungroup instead"): the way out has to be next to the door it warns
/// about, not two levels away in a member's form. The acts share one shape with
/// the rest of the app: move and copy pick the run up into
/// [itemClipboardProvider] and let the destination name itself (the run stays
/// where it is, dimmed, until it is put down), while the destructive one asks
/// first.
class _GroupMenu extends ConsumerWidget {
  const _GroupMenu({
    required this.groupId,
    required this.tripId,
    required this.label,
    required this.accent,
    required this.memberColors,
    this.stretchMembers,
  });

  final int groupId;

  /// The run's members, when a stretch of them can become a decision inside
  /// the run; null leaves the act out.
  final List<DayBlock>? stretchMembers;

  /// The run's current name, or null while it goes by the default label — what
  /// the rename prompt opens on.
  final String? label;

  /// Read off a member rather than the group row: the run is on screen, so its
  /// trip is not in doubt even if the groups stream has yet to arrive.
  final int tripId;
  final Color accent;

  /// Each member's own map color, what the color sheet opens on.
  final List<int?> memberColors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<_GroupAction>(
      tooltip: l10n.groupActions,
      icon: const Icon(Icons.more_vert, size: 20),
      iconColor: accent,
      onSelected: (action) async {
        final repo = ref.read(repositoryProvider);
        switch (action) {
          case _GroupAction.rename:
            final name = await showTextPromptDialog(
              context,
              title: l10n.groupNameLabel,
              hint: l10n.groupNameHint,
              initial: label ?? '',
              confirmLabel: l10n.save,
            );
            if (name != null) await repo.setGroupLabel(groupId, name);
          case _GroupAction.attachments:
            // The ticket covers the run, so it hangs off the run — and is
            // reached where everything else about the run is. A member's form
            // holds that member's own files and cannot speak for the band above
            // it.
            if (context.mounted) {
              showGroupAttachmentsSheet(context, groupId, tripId: tripId);
            }
          case _GroupAction.color:
            // Every member's own color, set at once: a journey or a ski day
            // reads as one thing on the map, and twenty lifts colored one by
            // one is the chore this saves.
            if (context.mounted) {
              await showGroupColorSheet(
                context,
                groupId: groupId,
                tripId: tripId,
                colors: memberColors,
              );
            }
          case _GroupAction.stretch:
            if (context.mounted) {
              await showRunStretchSheet(context, members: stretchMembers!);
            }
          case _GroupAction.ungroup:
            await repo.dissolveGroup(groupId);
          case _GroupAction.move:
          case _GroupAction.copy:
            ref
                .read(itemClipboardProvider.notifier)
                .hold(
                  HeldGroup(
                    tripId: tripId,
                    groupId: groupId,
                    mode: action == _GroupAction.move
                        ? HoldMode.move
                        : HoldMode.copy,
                  ),
                );
          case _GroupAction.delete:
            if (await _confirmDelete(context, l10n)) {
              await repo.deleteGroup(groupId);
            }
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _GroupAction.rename,
          child: Text(l10n.groupRename),
        ),
        PopupMenuItem(
          value: _GroupAction.attachments,
          child: Text(l10n.attachmentsLabel),
        ),
        PopupMenuItem(
          value: _GroupAction.color,
          child: Text(l10n.groupMapColor),
        ),
        if (stretchMembers != null)
          PopupMenuItem(
            value: _GroupAction.stretch,
            child: Text(l10n.groupStretchAlternatives),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(value: _GroupAction.move, child: Text(l10n.groupMoveTo)),
        PopupMenuItem(value: _GroupAction.copy, child: Text(l10n.groupCopyTo)),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _GroupAction.ungroup,
          child: Text(l10n.groupUngroup),
        ),
        PopupMenuItem(
          value: _GroupAction.delete,
          child: Text(l10n.groupDelete),
        ),
      ],
    );
  }

  Future<bool> _confirmDelete(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.groupDeleteQuestion),
        content: Text(l10n.groupDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    return confirmed == true;
  }
}

enum _GroupAction {
  rename,
  attachments,
  color,
  stretch,
  ungroup,
  move,
  copy,
  delete,
}

/// That a run carries files. A count on the band, opening the same sheet the
/// group menu does — the icon is quicker than the menu, and the menu is where it
/// is discovered.
class _GroupAttachmentBadge extends ConsumerWidget {
  const _GroupAttachmentBadge({
    required this.tripId,
    required this.groupId,
    required this.accent,
  });

  final int tripId;
  final int groupId;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(tripAttachmentCountsProvider(tripId)).value;
    final tally = counts?.byGroup[groupId] ?? const AttachmentTally();
    if (tally.total == 0) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final photos = [
      for (final photo in ref.watch(tripGalleryProvider(tripId)))
        if (photo.attachment.groupId == groupId) photo,
    ];

    // Icons without counts, unlike an entry's two lines: this band already
    // carries a label, the journey button, the ⋮ and the drag handle, and two
    // more numbers would leave a named run nowhere to be read. What the run
    // holds is one tap away in either case.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (photos.isNotEmpty)
          IconButton(
            tooltip: l10n.photosCount(photos.length),
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.photo_library_outlined),
            color: accent,
            onPressed: () =>
                showGallery(context, photos: photos, tripId: tripId),
          ),
        if (tally.documents > 0)
          IconButton(
            tooltip: l10n.documentsCount(tally.documents),
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.attach_file),
            color: accent,
            onPressed: () => showGroupDocumentsSheet(context, groupId),
          ),
      ],
    );
  }
}

/// The two lines under one entry, when it carries anything.
class _AttachmentBadge extends ConsumerWidget {
  const _AttachmentBadge({required this.item});

  final ItineraryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(tripAttachmentCountsProvider(item.tripId)).value;
    final tally = counts?.byItem[item.id] ?? const AttachmentTally();
    if (tally.total == 0) return const SizedBox.shrink();

    return _AttachmentLines(
      tripId: item.tripId,
      tally: tally,
      isMine: (a) => a.itemId == item.id,
      openDocuments: () => showItemDocumentsSheet(context, item.id),
    );
  }
}

/// What an entry carries, said as two lines: the photographs and the documents.
///
/// Apart, because they are two different acts. A photograph is *looked at* — the
/// gallery, one tap — while a document is *opened*, in a list from which each
/// one goes to whatever program understands it. One line saying "5 attachments"
/// answered neither question, and the icon had to guess which of the two a tap
/// would do.
///
/// The photographs of the **entry**, not of the trip: the entry is what you
/// pointed at. (The strip on the trip's own screen is where the whole trip's
/// pictures are walked.) A document that happens to be a picture is *not*
/// among them — it is under documents, which is exactly where its owner filed
/// it, and the list there opens it in a gallery of its own.
class _AttachmentLines extends ConsumerWidget {
  const _AttachmentLines({
    required this.tripId,
    required this.tally,
    required this.isMine,
    required this.openDocuments,
  });

  final int tripId;
  final AttachmentTally tally;

  /// Whether an attachment of the trip hangs on the thing these lines are under.
  final bool Function(Attachment) isMine;
  final VoidCallback openDocuments;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final photos = [
      for (final photo in ref.watch(tripGalleryProvider(tripId)))
        if (isMine(photo.attachment)) photo,
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (photos.isNotEmpty)
            _CountChip(
              icon: Icons.photo_library_outlined,
              label: l10n.photosCount(photos.length),
              onTap: () => showGallery(context, photos: photos, tripId: tripId),
            ),
          if (photos.isNotEmpty && tally.documents > 0)
            const SizedBox(width: 4),
          if (tally.documents > 0)
            _CountChip(
              icon: Icons.attach_file,
              label: l10n.documentsCount(tally.documents),
              onTap: openDocuments,
            ),
        ],
      ),
    );
  }
}

/// One of those two: an icon, a count, and a tap.
///
/// Padded well past the 14px glyph it draws — a target inside a timeline tile
/// competes with the tile's own tap, and losing that race opens the edit form
/// instead of the pictures.
class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: theme.colorScheme.primary),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Left gutter with a continuous rail line and a node marker.
/// An entry from an earlier day, drawn at the top of a day it runs into: the
/// morning a night train arrives, the middle day of a festival.
///
/// A reference and not the entry: it cannot be dragged (the entry belongs to the
/// day it starts on, and a day's list is indexed by its own blocks), carries no
/// costs (they are counted on the day the entry starts), and a tap opens the same
/// form the entry itself does. What it says is the one thing this day needs to
/// know about it — when it arrives or ends here, with the delay beside it — or
/// that it runs through the whole day. Drawn lighter than an entry, on a smaller
/// node, with a turn-down arrow saying it came from above.
class ContinuationTile extends ConsumerWidget {
  const ContinuationTile({
    super.key,
    required this.continuation,
    required this.onTap,
    this.isNow = false,
  });

  final Continuation continuation;
  final VoidCallback onTap;

  /// Whether the entry is under way right now — the night train still running
  /// on the morning it is due in.
  final bool isNow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final now = nowColor(theme);
    final item = continuation.item;
    final isTransport = item.kind == ItemKind.transport;
    final modeRow = isTransport
        ? ref.watch(transportModesByIdProvider)[item.mode]
        : null;

    final String header;
    final String? detail;
    if (isTransport) {
      final modeLabel = modeRow?.label(l10n) ?? l10n.modeOther;
      final line = item.title;
      header = (line != null && line.isNotEmpty)
          ? '$modeLabel · $line'
          : modeLabel;
      final route = [
        item.fromLocation ?? '',
        item.toLocation ?? '',
      ].where((s) => s.isNotEmpty).join('  →  ');
      detail = route.isEmpty ? null : route;
    } else {
      final hasTitle = item.title != null && item.title!.isNotEmpty;
      final place = item.location ?? '';
      header = hasTitle
          ? item.title!
          : (place.isNotEmpty ? place : l10n.untitledEntry);
      detail = hasTitle && (item.location?.isNotEmpty ?? false)
          ? item.location
          : null;
    }

    final muted = theme.colorScheme.onSurfaceVariant;
    final statusStyle = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.primary,
      fontWeight: FontWeight.w600,
    );
    final end = continuation.arrives ? endMark(item) : null;
    final status = <InlineSpan>[
      TextSpan(
        text: !continuation.arrives
            ? l10n.continuationAllDay
            : end == null
            ? l10n.continuationEnds
            : isTransport
            ? l10n.continuationArrives(formatMinutes(end.minutes))
            : l10n.continuationUntil(formatMinutes(end.minutes)),
      ),
      if (end?.delta case final delta?)
        TextSpan(
          text: ' (${formatSignedMinutes(delta)})',
          style: TextStyle(
            color: delayColor(theme, delta),
            fontWeight: FontWeight.w700,
          ),
        ),
    ];

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Gutter(
            child: Tooltip(
              message: l10n.continuationStarted,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isNow ? now : theme.colorScheme.outline,
                    width: isNow ? 2 : 1,
                  ),
                ),
                child: Icon(
                  isTransport
                      ? (modeRow?.icon ?? kDefaultTransportModeIcon)
                      : Icons.place_outlined,
                  size: 13,
                  color: muted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 4, top: 1),
                      child: Icon(
                        Icons.subdirectory_arrow_right,
                        size: 16,
                        color: muted,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text.rich(
                                  TextSpan(children: status),
                                  style: statusStyle,
                                ),
                              ),
                              if (isNow) ...[
                                const SizedBox(width: 8),
                                const NowBadge(),
                              ],
                            ],
                          ),
                          Text(
                            header,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: muted,
                            ),
                          ),
                          if (detail != null)
                            Text(
                              detail,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Gutter extends StatelessWidget {
  const _Gutter({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: kTimelineGutterWidth,
      child: TimelineRail(child: Center(child: child)),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.item,
    required this.accent,
    required this.onTap,
    required this.dragHandle,
    required this.costsSection,
    required this.isNow,
  });

  final ItineraryItem item;
  final Color accent;
  final VoidCallback onTap;
  final Widget? dragHandle;
  final Widget costsSection;
  final bool isNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = nowColor(theme);
    final hasTimes = ItemTimes.hasAny(item);
    final title = (item.title != null && item.title!.isNotEmpty)
        ? item.title!
        : (item.location?.isNotEmpty ?? false)
        ? item.location!
        : AppLocalizations.of(context).untitledEntry;
    final hasSubLocation =
        item.title != null &&
        item.title!.isNotEmpty &&
        item.location != null &&
        item.location!.isNotEmpty;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Gutter(
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                // The ring both punches the rail out from behind the node and,
                // on the entry under way, marks it.
                border: Border.all(
                  color: isNow ? now : theme.colorScheme.surface,
                  width: isNow ? 3 : 2,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Card(
                color: isNow
                    ? Color.alphaBlend(
                        now.withValues(alpha: 0.10),
                        theme.colorScheme.surfaceContainerHighest,
                      )
                    : theme.colorScheme.surfaceContainerHighest,
                shape: isNow
                    ? RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: now, width: 1.5),
                      )
                    : null,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hasTimes || isNow)
                                Row(
                                  children: [
                                    if (hasTimes)
                                      Flexible(
                                        child: ItemTimes(
                                          item: item,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color:
                                                    theme.colorScheme.primary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    if (isNow) ...[
                                      const SizedBox(width: 8),
                                      const NowBadge(),
                                    ],
                                  ],
                                ),
                              Text(
                                title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (hasSubLocation)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.place_outlined,
                                        size: 14,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          item.location!,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (item.notes != null && item.notes!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: NoteText(
                                    item.notes!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              _AttachmentBadge(item: item),
                              costsSection,
                            ],
                          ),
                        ),
                        ?dragHandle,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransportRow extends ConsumerWidget {
  const _TransportRow({
    required this.item,
    required this.onTap,
    required this.dragHandle,
    required this.costsSection,
    required this.isNow,
    required this.onShowJourney,
    required this.onEditRoute,
  });

  final ItineraryItem item;
  final VoidCallback onTap;
  final Widget? dragHandle;
  final Widget costsSection;
  final bool isNow;
  final VoidCallback? onShowJourney;
  final VoidCallback? onEditRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final now = nowColor(theme);
    final modeRow = ref.watch(transportModesByIdProvider)[item.mode];
    final modeIcon = modeRow?.icon ?? kDefaultTransportModeIcon;
    final modeLabel = modeRow?.label(l10n) ?? l10n.modeOther;
    final hasTimes = ItemTimes.hasAny(item);
    // The line/train number (e.g. "ICE 509"), stored as the item title, shown
    // next to the mode label. Direction and platform ride along in the notes.
    final line = item.title;
    final header = (line != null && line.isNotEmpty)
        ? '$modeLabel · $line'
        : modeLabel;
    final from = item.fromLocation ?? '';
    final to = item.toLocation ?? '';
    final route = [from, to].where((s) => s.isNotEmpty).join('  →  ');

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Gutter(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                shape: BoxShape.circle,
                border: isNow ? Border.all(color: now, width: 2) : null,
              ),
              child: Icon(
                modeIcon,
                size: 17,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 4,
                ),
                child: Row(
                  children: [
                    Expanded(
                      // IntrinsicHeight (needed for the rail) hands this branch a
                      // height equal to the *intrinsic* text height; on web the
                      // laid-out text is ~1px taller, which would overflow the
                      // row. OverflowBox lets that sub-pixel overrun paint into
                      // the padding instead of asserting.
                      child: OverflowBox(
                        maxHeight: double.infinity,
                        alignment: Alignment.topLeft,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // A Wrap, not a Row: a title too long for the
                            // line takes up to two lines of its own and the
                            // times move below it, whole, rather than being
                            // squeezed to nothing beside it.
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  header,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (hasTimes)
                                  ItemTimes(
                                    item: item,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                if (isNow) const NowBadge(),
                              ],
                            ),
                            if (route.isNotEmpty)
                              Text(
                                route,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (item.notes != null && item.notes!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: NoteText(
                                  item.notes!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            _AttachmentBadge(item: item),
                            costsSection,
                          ],
                        ),
                      ),
                    ),
                    // An imported leg standing outside a group carries its own
                    // way into the journey sheet; inside a group the run's
                    // header has it.
                    if (onShowJourney case final show?)
                      IconButton(
                        tooltip: l10n.journeyDetails,
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.route),
                        onPressed: show,
                      ),
                    if (onEditRoute case final edit?)
                      IconButton(
                        tooltip: l10n.routeEdit,
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.polyline_outlined),
                        onPressed: edit,
                      ),
                    // An imported leg (one with a routing trip id) can pull its
                    // live times; a walk transfer or hand-entered leg cannot.
                    if (item.sourceTripId != null)
                      LiveRefreshButton(item: item),
                    ?dragHandle,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cost chips under an itinerary item plus a per-currency subtotal when there
/// is more than one. Renders nothing when the item has no costs; costs are
/// added from the item's detail sheet.
class _CostsSection extends ConsumerWidget {
  const _CostsSection({
    required this.costs,
    required this.localeName,
    required this.onTapCost,
  });

  final List<Cost> costs;
  final String localeName;
  final ValueChanged<Cost> onTapCost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (costs.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final book = ref.watch(currencyBookProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final cost in costs)
                CostChip(cost: cost, onTap: () => onTapCost(cost)),
            ],
          ),
          if (costs.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 4),
              child: Text(
                '${l10n.costsTotal}: '
                '${formatTotals(sumByCurrency(costs, book), book, localeName)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
