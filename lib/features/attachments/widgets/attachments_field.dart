import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/byte_format.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/tables.dart';
import '../../../l10n/app_localizations.dart';
import '../application/attachment_providers.dart';
import '../application/camera.dart';
import '../attachment_flow.dart';
import '../camera_flow.dart';
import '../presentation/attachment_sheet.dart';
import '../presentation/gallery_screen.dart';
import '../trip_gallery.dart';

/// Opens the documents of one entry, from the line under it.
///
/// A gallery is for the photographs; this is the other half — the tickets and
/// the bookings, in a list from which each one goes on to whatever program
/// understands it. A document that is a picture is here too, by the rule that
/// what it *is* was decided at the door it came through: tapping it opens a
/// gallery of this entry's picture-documents, so a `.png` ticket can still be
/// looked at without pretending to be a photograph of the trip.
Future<void> showItemDocumentsSheet(BuildContext context, int itemId) =>
    _showAttachmentsSheet(
      context,
      AttachmentsField(itemId: itemId, only: AttachmentKind.document),
    );

/// The same, for a run: its shared tickets.
Future<void> showGroupDocumentsSheet(BuildContext context, int groupId) =>
    _showAttachmentsSheet(
      context,
      AttachmentsField(groupId: groupId, only: AttachmentKind.document),
    );

/// Opens what a whole run carries, from the label above it.
///
/// A sheet of its own rather than a section of some member's form: a run has no
/// form, and picking one of its legs to hold the shared ticket would be the same
/// accident the group menu exists to undo.
Future<void> showGroupAttachmentsSheet(
  BuildContext context,
  int groupId, {
  int? tripId,
}) => _showAttachmentsSheet(
  context,
  AttachmentsField(groupId: groupId, coverTripId: tripId),
);

/// The frame all three share: a scrolling sheet holding one field.
Future<void> _showAttachmentsSheet(BuildContext context, Widget field) {
  return showAppSheet<void>(
    context,
    builder: (_) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(child: field),
      ),
    ),
  );
}

/// The files hanging on one entry or one run, in the form that edits it.
///
/// Shown for something that **already exists**, for the reason [TrackField]
/// is: an attachment hangs off a row, and a form being filled in for a new entry
/// has no row yet. That form offers the *Add* buttons alone, and the first one
/// pressed adds the entry before it picks the file.
///
/// Exactly one of [itemId], [groupId] and [tripId] is set: an attachment
/// belongs to an entry, to a run, or to the trip, never to two of them. The
/// run's is reached from the label above it, where everything about a run is
/// done; the trip's from its own section on the trip screen, since a file filed
/// there appears on no timeline row and would be forgotten behind a menu.
class AttachmentsField extends ConsumerWidget {
  const AttachmentsField({
    super.key,
    this.itemId,
    this.groupId,
    this.tripId,
    this.only,
    this.coverTripId,
  }) : assert(
         (itemId == null ? 0 : 1) +
                 (groupId == null ? 0 : 1) +
                 (tripId == null ? 0 : 1) ==
             1,
         'An attachment belongs to exactly one of an item, a group, or a trip.',
       );

  final int? itemId;
  final int? groupId;
  final int? tripId;

  /// Narrows the list — and the *Add* buttons — to one kind. Null lists
  /// everything, which is what the item form wants; the documents sheet reached
  /// from the timeline sets it, since the photographs there are already one tap
  /// away in the gallery beside it.
  final AttachmentKind? only;

  /// The trip a gallery opened from the **Photos** section belongs to, so it
  /// can offer the cover star. Null leaves the star off.
  ///
  /// It has to be handed in because an attachment names one of three owners and
  /// only one of them is the trip: an entry or a run knows its trip, this widget
  /// does not. A trip-level field needs no argument — it *is* the trip, and
  /// [tripId] answers.
  final int? coverTripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final attachments =
        ref
            .watch(
              itemId != null
                  ? itemAttachmentsProvider(itemId!)
                  : groupId != null
                  ? groupAttachmentsProvider(groupId!)
                  : tripAttachmentsProvider(tripId!),
            )
            .value ??
        const <Attachment>[];

    List<Attachment> of(AttachmentKind kind) => [
      for (final a in attachments)
        if (a.kind == kind) a,
    ];

    // Narrowed to one kind — the documents sheet reached from the timeline —
    // there is one section and no heading to choose between.
    if (only case final kind?) {
      return _Section(
        title: kind == AttachmentKind.photo
            ? l10n.photosTitle
            : l10n.documentsTitle,
        attachments: of(kind),
        onReorder: (ids) => _reorder(ref, ids),
        coverTripId: kind == AttachmentKind.photo
            ? (coverTripId ?? tripId)
            : null,
        addLabel: kind == AttachmentKind.photo
            ? l10n.attachmentsAddPhoto
            : l10n.attachmentsAddFile,
        addIcon: kind == AttachmentKind.photo
            ? Icons.add_photo_alternate_outlined
            : Icons.attach_file,
        onAdd: () => _add(context, ref, kind),
        onTakePhoto: kind == AttachmentKind.photo
            ? () => _takePhoto(context, ref)
            : null,
      );
    }

    // Two headed sections rather than one list under "Attachments". They are
    // two different things to have — one is looked at, the other is opened —
    // and a flat list made the reader sort a ticket from a photograph by its
    // icon. Each carries its own *Add*, so which door a file comes through (and
    // therefore what it becomes) is chosen where the thing itself is listed.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Section(
          title: l10n.photosTitle,
          attachments: of(AttachmentKind.photo),
          onReorder: (ids) => _reorder(ref, ids),
          // Only here. A document is not the trip's photograph, so a gallery of
          // documents offers no star: `coverPhoto` resolves against the trip's
          // photographs, and one chosen there would be looked up, not found,
          // and silently fall back to the derived picture.
          coverTripId: coverTripId ?? tripId,
          addLabel: l10n.attachmentsAddPhoto,
          addIcon: Icons.add_photo_alternate_outlined,
          onAdd: () => _add(context, ref, AttachmentKind.photo),
          onTakePhoto: () => _takePhoto(context, ref),
        ),
        const SizedBox(height: 8),
        _Section(
          title: l10n.documentsTitle,
          attachments: of(AttachmentKind.document),
          onReorder: (ids) => _reorder(ref, ids),
          addLabel: l10n.attachmentsAddFile,
          addIcon: Icons.attach_file,
          onAdd: () => _add(context, ref, AttachmentKind.document),
        ),
      ],
    );
  }

  void _reorder(WidgetRef ref, List<int> orderedIds) {
    ref.read(repositoryProvider).reorderAttachments(orderedIds);
  }

  void _takePhoto(BuildContext context, WidgetRef ref) {
    takePhoto(context, ref, itemId: itemId, groupId: groupId, tripId: tripId);
  }

  void _add(BuildContext context, WidgetRef ref, AttachmentKind kind) {
    addAttachments(
      context,
      ref,
      itemId: itemId,
      groupId: groupId,
      tripId: tripId,
      kind: kind,
    );
  }
}

/// *Take photo*, where there is a camera app to take one, and nothing elsewhere.
///
/// Shared with the form of a new entry, which adds the entry before it opens
/// the camera.
class TakePhotoButton extends ConsumerWidget {
  const TakePhotoButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(cameraProvider).supported) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.photo_camera_outlined),
      label: Text(AppLocalizations.of(context).attachmentsTakePhoto),
    );
  }
}

/// One headed list of files, with the button that adds another of its kind.
///
/// An empty section is its heading and its button, and nothing else: there is
/// no line saying "nothing here", because a heading over an invitation already
/// says it — and two of those, one per kind, would be noise where the point is
/// to see at a glance what there is.
class _Section extends ConsumerWidget {
  const _Section({
    required this.title,
    required this.attachments,
    required this.addLabel,
    required this.addIcon,
    required this.onAdd,
    required this.onReorder,
    this.onTakePhoto,
    this.coverTripId,
  });

  final String title;
  final List<Attachment> attachments;

  /// Called with this section's ids in their new order.
  final ValueChanged<List<int>> onReorder;

  /// The trip whose cover a picture here may become, or null for no star.
  final int? coverTripId;
  final String addLabel;
  final IconData addIcon;
  final VoidCallback onAdd;

  /// Opens the camera, in the section photographs are listed in.
  final VoidCallback? onTakePhoto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // What a gallery opened from this section walks: its own pictures, in the
    // order they are listed. A document that is a picture is here too — filed
    // under documents, and still something that can be looked at.
    final viewable = [
      for (final a in attachments)
        if (a.isViewable) a,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title, style: theme.textTheme.labelLarge),
            if (attachments.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                '${attachments.length}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        // Draggable, because the order is the user's and it is read in several
        // places: which picture a gallery opens on, what the PDF prints first,
        // and — where nobody has chosen one — which photograph the trip's card
        // shows. An explicit handle rather than a long press on the row: the
        // row's own tap opens the picture, and the two gestures would race.
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: attachments.length,
          // `newIndex` already accounts for the removal at `oldIndex`.
          onReorderItem: (oldIndex, newIndex) {
            final ids = [for (final a in attachments) a.id];
            ids.insert(newIndex, ids.removeAt(oldIndex));
            onReorder(ids);
          },
          itemBuilder: (context, index) {
            final attachment = attachments[index];
            return AttachmentTile(
              key: ValueKey(attachment.id),
              attachment: attachment,
              // A picture opens the gallery of *this section*, at itself; a
              // file nothing here can draw is opened by whatever program on
              // the device reads it, since opening it is what it is for. Where
              // nothing will, the sheet opens instead and says so, with *Share*
              // in reach — the way out named beside the problem.
              onTap: () async {
                if (attachment.isViewable) {
                  await showGallery(
                    context,
                    photos: [
                      for (final a in viewable) GalleryPhoto(attachment: a),
                    ],
                    initialIndex: viewable.indexOf(attachment),
                    tripId: coverTripId,
                  );
                  return;
                }
                if (await openAttachment(ref, attachment)) return;
                if (!context.mounted) return;
                await showAttachmentSheet(
                  context,
                  attachment,
                  tripId: coverTripId,
                  openFailed: true,
                );
              },
              // The sheet — rename, share, delete — on every row, now that no
              // row's tap leads to it.
              onMore: () =>
                  showAttachmentSheet(context, attachment, tripId: coverTripId),
              dragHandle: ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(
                    Icons.drag_indicator,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            children: [
              TextButton.icon(
                onPressed: onAdd,
                icon: Icon(addIcon),
                label: Text(addLabel),
              ),
              if (onTakePhoto case final take?)
                TakePhotoButton(onPressed: take),
            ],
          ),
        ),
      ],
    );
  }
}

/// One attachment as a row: what it is, what it costs, and a way in.
///
/// A photo shows its stored thumbnail rather than a scaled-down original — the
/// whole reason one is kept beside it — and a document shows an icon, because
/// there is nothing else it can honestly show.
class AttachmentTile extends StatelessWidget {
  const AttachmentTile({
    super.key,
    required this.attachment,
    this.onTap,
    this.onMore,
    this.dragHandle,
  });

  final Attachment attachment;
  final VoidCallback? onTap;

  /// Opens what can be done to the file, behind a ⋮ at the end of the row.
  final VoidCallback? onMore;

  /// The grip that reorders this row, when the list it is in can be reordered.
  final Widget? dragHandle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final thumbnail = attachment.thumbnail;
    final positioned = attachment.lat != null && attachment.lon != null;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: SizedBox(
        width: 44,
        height: 44,
        child: thumbnail != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.memory(thumbnail, fit: BoxFit.cover),
              )
            : Icon(
                attachment.kind == AttachmentKind.photo
                    ? Icons.image_outlined
                    : Icons.insert_drive_file_outlined,
                color: theme.colorScheme.onSurfaceVariant,
              ),
      ),
      title: Text(
        attachment.name ?? l10n.attachmentsLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        formatBytes(attachment.byteSize),
        style: theme.textTheme.bodySmall,
      ),
      // A pin and nothing more: that the photo has a position is worth showing
      // in a list, where it came from is not — that is a question for the sheet.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (positioned)
            Icon(
              Icons.place_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          if (onMore case final more?)
            IconButton(
              tooltip: l10n.attachmentMore,
              icon: const Icon(Icons.more_vert),
              onPressed: more,
            ),
          ?dragHandle,
        ],
      ),
      onTap: onTap,
    );
  }
}
