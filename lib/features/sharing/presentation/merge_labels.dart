import '../../../core/format/date_format.dart';
import '../../../core/format/money_format.dart';
import '../../../data/database/daos/trip_merge_dao.dart' show TripMergeOffer;
import '../../../data/database/tables.dart' show kRoutineAnchorDay;
import '../../../l10n/app_localizations.dart';
import '../../itinerary/widgets/transport_mode.dart';
import '../merge/trip_changes.dart';
import '../merge/trip_refusals.dart' show ChangeKey;

/// Puts the records and fields of a merge into words.
///
/// The names and fields are those of `trip_entries.dart`. One that is not known
/// here comes from a newer app and is shown under its own name.
class MergeLabels {
  const MergeLabels(
    this.l10n,
    this.localeName,
    this.offer, {
    this.isRoutine = false,
  });

  final AppLocalizations l10n;
  final String localeName;
  final TripMergeOffer offer;

  /// A routine's days are numbers rather than dates.
  final bool isRoutine;

  /// What kind of thing a record of [type] is.
  String type(String type) => switch (type) {
    'item' => l10n.mergeTypeEntry,
    'group' => l10n.mergeTypeGroup,
    'decision' => l10n.decisionDefaultLabel,
    'option' => l10n.mergeTypeOption,
    'cost' => l10n.mergeTypeCost,
    'attachment' => l10n.mergeTypeAttachment,
    'checklist' => l10n.checklist,
    'checklistItem' => l10n.mergeTypeChecklistItem,
    'track' => l10n.mergeTypeTrack,
    'participant' => l10n.mergeTypeParticipant,
    _ => type,
  };

  /// What the record [id] is called.
  String name(String id) {
    final entry = offer.entries[id];
    if (entry == null) return '';
    final f = entry.fields;
    return switch (entry.type) {
      'trip' => offer.title,
      'item' =>
        _text(f['title']) ??
            _text(_part(f['location'], 'name')) ??
            _ends(f['route']) ??
            l10n.untitledEntry,
      'group' => _text(f['label']) ?? l10n.groupDefaultLabel,
      'decision' => _text(f['label']) ?? l10n.decisionDefaultLabel,
      'option' => _text(f['label']) ?? l10n.optionLetter(_letter(id)),
      'cost' => [?_text(f['reason']), ?_amount(f['amount'])].join(', '),
      'participant' => _text(f['name']) ?? type(entry.type),
      'checklistItem' => _text(f['label']) ?? type(entry.type),
      'checklist' => _text(f['title']) ?? type(entry.type),
      _ => _text(f['name']) ?? type(entry.type),
    };
  }

  /// What the field [name] is called where it goes from [before] to [after].
  String field(String name, Object? before, Object? after) => switch (name) {
    'title' => l10n.fieldTitle,
    'destination' => l10n.fieldDestination,
    'dates' => l10n.fieldDates,
    'notes' => l10n.fieldNotes,
    'color' => l10n.mergeFieldColor,
    'cover' => l10n.mergeFieldCover,
    'label' || 'name' => l10n.mergeFieldName,
    // One field in a merge, but usually only one part of it changed.
    'place' when _part(before, 'day') != _part(after, 'day') => l10n.fieldDay,
    'place' when _part(before, 'option') != _part(after, 'option') =>
      l10n.alternatives,
    'place' => l10n.grouping,
    'chosen' => l10n.optionChosen,
    'planned' => l10n.mergeFieldTimes,
    'actual' => l10n.actualTimes,
    'location' => l10n.fieldPlace,
    'mode' => l10n.fieldMode,
    'route' => l10n.mergeFieldRoute,
    'chord' || 'display' => l10n.mergeFieldDisplay,
    'line' => l10n.mergeTypeTrack,
    'position' => l10n.mergeFieldPosition,
    'on' || 'item' || 'decision' || 'checklist' => l10n.mergeFieldAssignment,
    'amount' => l10n.costAmount,
    'reason' => l10n.costReason,
    'paid' => l10n.costPaid,
    'split' => l10n.mergeFieldSplit,
    'done' => l10n.mergeFieldDone,
    _ => name,
  };

  /// [value] of the field [name], or null when words do not do it justice.
  String? value(String name, Object? value) => switch (name) {
    'title' ||
    'destination' ||
    'notes' ||
    'label' ||
    'name' ||
    'reason' => _text(value) ?? l10n.mergeEmpty,
    'dates' => formatDateRange(
      l10n,
      localeName,
      _day(_part(value, 'start')),
      _day(_part(value, 'end')),
    ),
    'cover' => switch (_part(value, 'photo')) {
      final String photo => this.name(photo),
      _ => l10n.mergeEmpty,
    },
    'place' => [
      if (_day(_part(value, 'day')) case final day?)
        isRoutine
            ? l10n.routineDayNumber(daysBetween(kRoutineAnchorDay, day) + 1)
            : formatDay(day, localeName),
      for (final part in ['option', 'group'])
        if (_part(value, part) case final String id) this.name(id),
    ].join(', '),
    'chosen' ||
    'item' ||
    'decision' ||
    'checklist' => value is String ? this.name(value) : l10n.mergeEmpty,
    'planned' || 'actual' => _times(value),
    'location' =>
      _text(_part(value, 'name')) ?? _coordinates(value) ?? l10n.mergeEmpty,
    'position' => _coordinates(value) ?? l10n.attachmentPositionNone,
    'mode' =>
      value is String ? labelForTransportModeKey(value, l10n) : l10n.mergeEmpty,
    // An arrow already stands between the two versions.
    'route' => _ends(value, separator: '–'),
    'on' => switch (_part(value, 'item') ?? _part(value, 'group')) {
      final String id => this.name(id),
      _ => offer.title,
    },
    'amount' => _amount(value),
    'paid' || 'done' => value == true ? l10n.mergeYes : l10n.mergeNo,
    'split' => _split(value),
    _ => null,
  };

  /// What happened to one record, a line for each detail that can be refused.
  Map<ChangeKey, String> change(TripChange change) {
    final id = change.recordId;
    return switch (change.kind) {
      TripChangeKind.added => {
        (recordId: id, field: null): '${type(change.type)}: ${l10n.mergeAdded}',
      },
      TripChangeKind.deleted => {
        (recordId: id, field: null):
            '${type(change.type)}: ${l10n.mergeDeleted}',
      },
      TripChangeKind.changed => {
        for (final name in change.fields)
          (recordId: id, field: name): _detail(
            name,
            change.before[name],
            change.after[name],
          ),
      },
    };
  }

  String _detail(String name, Object? before, Object? after) {
    final label = field(name, before, after);
    // Two notes side by side are not read in a list.
    if (name == 'notes') return label;
    final (old, now) = (value(name, before), value(name, after));
    return old == null || now == null || old == now
        ? label
        : '$label: $old → $now'.replaceAll('\n', ', ');
  }

  String _letter(String option) {
    final siblings = [
      for (final MapEntry(key: id, value: entry) in offer.entries.entries)
        if (entry.type == 'option' &&
            entry.fields['decision'] ==
                offer.entries[option]!.fields['decision'])
          (entry.fields['order'], id),
    ];
    int order(Object? value) => value is int ? value : 0;
    siblings.sort((a, b) {
      final byOrder = order(a.$1).compareTo(order(b.$1));
      return byOrder != 0 ? byOrder : a.$2.compareTo(b.$2);
    });
    return String.fromCharCode(65 + siblings.indexWhere((s) => s.$2 == option));
  }

  String _times(Object? value) {
    int? minutes(String part) => switch (_part(value, part)) {
      final int minutes => minutes,
      _ => null,
    };
    final times = formatTimeRange(
      minutes('start'),
      minutes('end'),
      endDayOffset: minutes('endDay') ?? 0,
    );
    return [
      times.isEmpty ? l10n.mergeEmpty : times,
      if (_part(value, 'zones') case final List<dynamic> zones)
        zones.join(' – '),
    ].join(', ');
  }

  String? _ends(Object? route, {String separator = '→'}) {
    final from = _text(_part(_part(route, 'from'), 'name'));
    final to = _text(_part(_part(route, 'to'), 'name'));
    return from == null && to == null
        ? null
        : '${from ?? '?'} $separator ${to ?? '?'}';
  }

  String? _amount(Object? value) => switch (value) {
    {'minor': final int minor, 'currency': final String code} => formatMoney(
      minor,
      offer.currencies[code] ?? CurrencyInfo(code: code, symbol: code),
      localeName,
    ),
    _ => null,
  };

  String _split(Object? value) {
    String? names(String part) => switch (_part(value, part)) {
      final List<dynamic> names when names.isNotEmpty => names.join(', '),
      _ => null,
    };
    final payer = _text(_part(value, 'payer'));
    final among = names('among');
    final invited = names('invited');
    return [
      payer == null ? l10n.costPaidByNone : l10n.costPaidByName(payer),
      if (among != null) '${l10n.costPaidFor}: $among',
      if (invited != null) '${l10n.costInvited}: $invited',
    ].join('\n');
  }

  String? _coordinates(Object? value) =>
      switch ((_part(value, 'lat'), _part(value, 'lon'))) {
        (final num lat, final num lon) =>
          '${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}',
        _ => null,
      };

  static Object? _part(Object? value, String part) =>
      value is Map ? value[part] : null;

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static DateTime? _day(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}
