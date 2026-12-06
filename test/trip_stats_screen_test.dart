import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/costs/application/cost_providers.dart';
import 'package:travelplanner/features/costs/presentation/trip_stats_screen.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/core/format/distance_total_format.dart';
import 'package:travelplanner/data/database/track_points.dart';
import 'package:travelplanner/features/itinerary/application/itinerary_providers.dart';
import 'package:travelplanner/features/itinerary/application/transport_mode_providers.dart';
import 'package:travelplanner/features/map/map_features.dart';
import 'package:travelplanner/features/trips/application/trip_providers.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

import 'currency_fixture.dart';

/// Covers how the balances section reports settlements: the figure no expense
/// explains is named, and a suggested payment can be booked as one.
void main() {
  final trip = Trip(
    id: 1,
    title: 'Rome',
    destination: '',
    kind: TripKind.trip,
    colorValue: 0xFF112233,
    coverHidden: false,
    photosCollapsed: false,
    createdAt: DateTime(2026),
  );

  Cost cost(
    int id,
    int minor, {
    String reason = 'Dinner',
    String? paidBy,
    bool isTransfer = false,
    bool isReimbursement = false,
    int? itemId,
  }) => Cost(
    id: id,
    itemId: itemId,
    tripId: itemId == null ? 1 : null,
    amountMinor: minor,
    currency: eurId,
    reason: reason,
    paidBy: paidBy,
    paid: false,
    isTransfer: isTransfer || isReimbursement,
    isReimbursement: isReimbursement,
    createdAt: DateTime(2026),
  );

  Person person(int id, String name) => Person(id: id, name: name, isMe: false);

  /// Pumps the statistics screen over a fixed set of costs. The rosters are
  /// plain streams — drift's `.watch()` never resolves under the fake-async
  /// clock — but the statistics themselves are the real `computeTripStats`.
  Future<void> pumpStats(
    WidgetTester tester, {
    required List<Cost> costs,
    required Map<int, List<Person>> beneficiaries,
    Map<int, Set<String>> invited = const {},
    List<ItineraryItem> items = const [],
    Map<int, List<TrackLine>> tracks = const {},
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...currencyOverrides,
          tripProvider(1).overrideWith((ref) => Stream.value(trip)),
          countedCostsProvider(1).overrideWith((ref) => Stream.value(costs)),
          tripInvitedProvider(1).overrideWith((ref) => Stream.value(invited)),
          tripBeneficiariesProvider(
            1,
          ).overrideWith((ref) => Stream.value(beneficiaries)),
          tripParticipantsProvider(
            1,
          ).overrideWith((ref) => Stream.value(const [])),
          itineraryProvider(1).overrideWith((ref) => Stream.value(items)),
          tripTracksProvider(1).overrideWith((ref) => Stream.value(tracks)),
          alternativeBranchesProvider(
            1,
          ).overrideWith((ref) => Stream.value(const {})),
          transportModesProvider.overrideWith((ref) => Stream.value(const [])),
          reasonRowsProvider.overrideWith((ref) => Stream.value(const [])),
          mePersonProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const TripStatsScreen(tripId: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a settled amount is named beside the person it belongs to', (
    tester,
  ) async {
    // Ann paid 60 for the three of them; Bo has since handed her his 20 back.
    final dinner = cost(1, 6000, paidBy: 'Ann');
    final repayment = cost(2, 2000, reason: '', paidBy: 'Bo', isTransfer: true);
    await pumpStats(
      tester,
      costs: [dinner, repayment],
      beneficiaries: {
        1: [person(1, 'Ann'), person(2, 'Bo'), person(3, 'Cy')],
        2: [person(1, 'Ann')],
      },
    );

    // The trip's spending is the dinner alone…
    expect(find.text('1 expense'), findsOneWidget);
    // …while the balances account for the repayment on both sides.
    expect(find.text('paid back €20.00'), findsOneWidget);
    expect(find.text('received €20.00'), findsOneWidget);
    // Bo is square, so only Cy is left to settle.
    expect(find.text('Cy pays Ann'), findsOneWidget);
    expect(find.text('Bo pays Ann'), findsNothing);
  });

  testWidgets('a reimbursement is reported, and nobody owes its source', (
    tester,
  ) async {
    // Ann paid her own hotel; her employer paid her an allowance of 280.
    final hotel = cost(1, 30000, reason: 'Hotel', paidBy: 'Ann');
    final allowance = cost(
      2,
      28000,
      reason: '',
      paidBy: 'Employer',
      isReimbursement: true,
    );
    await pumpStats(
      tester,
      costs: [hotel, allowance],
      beneficiaries: {
        1: [person(1, 'Ann')],
        2: [person(1, 'Ann')],
      },
    );

    expect(find.text('€280.00 reimbursed'), findsOneWidget);
    expect(find.text('Reimbursed by'), findsOneWidget);
    expect(find.text('Employer'), findsOneWidget);
    expect(
      find.text('share €300.00 · reimbursed €280.00 · own cost €20.00'),
      findsOneWidget,
    );
    // Booked as a settlement this would read "Ann pays Employer".
    expect(find.text("Everyone's even — nothing to settle."), findsOneWidget);
    expect(find.textContaining('pays'), findsNothing);
  });

  testWidgets('a guest owes nothing, and the balances say why', (tester) async {
    // Ann paid 90 for Ann, Bo and Cy; Bo was invited, Cy repays.
    final dinner = cost(1, 9000, paidBy: 'Ann');
    await pumpStats(
      tester,
      costs: [dinner],
      beneficiaries: {
        1: [person(1, 'Ann'), person(2, 'Bo'), person(3, 'Cy')],
      },
      invited: {
        1: {'Bo'},
      },
    );

    expect(find.text('invited to €30.00'), findsOneWidget);
    expect(find.text('invited others to €30.00'), findsOneWidget);
    expect(find.text('Cy pays Ann'), findsOneWidget);
    expect(find.text('Bo pays Ann'), findsNothing);
  });

  testWidgets('a suggested payment opens the settlement form, prefilled', (
    tester,
  ) async {
    final dinner = cost(1, 6000, paidBy: 'Ann');
    await pumpStats(
      tester,
      costs: [dinner],
      beneficiaries: {
        1: [person(1, 'Ann'), person(2, 'Bo')],
      },
    );

    expect(find.text('Bo pays Ann'), findsOneWidget);
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();

    // The sheet opens as a settlement carrying the suggestion's amount…
    expect(find.text('Record settlement'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '30.00'), findsOneWidget);
    // …and its two ends, which is what makes it one tap.
    expect(find.widgetWithText(TextFormField, 'Bo'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Ann'), findsOneWidget);
  });

  testWidgets(
    'the transport tab adds up distance and climb, and qualifies it',
    (tester) async {
      ItineraryItem leg(
        int id,
        TransportMode mode, {
        LatLng? from,
        LatLng? to,
      }) => ItineraryItem(
        id: id,
        tripId: 1,
        date: DateTime(2026, 7, 5),
        sortOrder: id,
        kind: ItemKind.transport,
        endDayOffset: 0,
        chordDisplay: TrackDisplay.auto,
        mode: mode.index + 1,
        fromLat: from?.latitude,
        fromLon: from?.longitude,
        toLat: to?.latitude,
        toLon: to?.longitude,
      );
      const walked = [LatLng(47, 11), LatLng(47.02, 11.05), LatLng(47, 11.1)];
      const flown = [LatLng(47, 11), LatLng(48, 11)];
      String km(double meters) => formatDistanceTotal(meters, 'en');

      await pumpStats(
        tester,
        costs: const [],
        beneficiaries: const {},
        items: [
          leg(1, TransportMode.walk),
          leg(2, TransportMode.flight, from: flown.first, to: flown.last),
          leg(3, TransportMode.bus),
        ],
        tracks: {
          1: [
            TrackLine(
              id: 1,
              points: walked,
              source: TrackSource.recorded,
              encodedElevations: encodeTrackElevations(const [500, 700, 600]),
            ),
          ],
        },
      );
      await tester.tap(find.text('Transport'));
      await tester.pumpAndSettle();

      final walkedMeters = lineLength(walked);
      final flownMeters = lineLength(flown);
      expect(find.text(km(walkedMeters + flownMeters)), findsOneWidget);
      // The flight carries no line, so its distance is only straight-line, and
      // the header and its row say so.
      expect(
        find.text('${km(flownMeters)} of it as the crow flies'),
        findsNWidgets(2),
      );
      expect(find.text('↑ 200 m  ↓ 100 m'), findsOneWidget);
      expect(find.text('1 leg with no measurable length'), findsOneWidget);
      // The bus has neither a line nor its ends: no distance, not a zero one.
      expect(find.text('–'), findsOneWidget);
    },
  );

  testWidgets('narrowed to some days, it counts their expenses and says what '
      'it left out', (tester) async {
    ItineraryItem place(int id, DateTime date) => ItineraryItem(
      id: id,
      tripId: 1,
      date: date,
      sortOrder: id,
      kind: ItemKind.place,
      endDayOffset: 0,
      chordDisplay: TrackDisplay.auto,
      title: 'Stop $id',
    );
    final ann = person(1, 'Ann');
    await pumpStats(
      tester,
      costs: [
        cost(1, 1000, paidBy: 'Ann', itemId: 1),
        cost(2, 2000, paidBy: 'Ann', itemId: 2),
        cost(3, 4000, paidBy: 'Ann', reason: 'Hotel'),
      ],
      beneficiaries: {
        1: [ann],
        2: [ann],
        3: [ann],
      },
      items: [place(1, DateTime(2026, 7, 6)), place(2, DateTime(2026, 7, 7))],
    );
    expect(find.text('3 expenses'), findsOneWidget);
    expect(find.text('Balances'), findsOneWidget);

    await tester.tap(find.byTooltip('Days'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Tue, Jul 7'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Monday's dinner alone: Tuesday's is on another day, and the hotel was
    // booked for the whole trip.
    expect(find.text('1 of 2 days'), findsOneWidget);
    expect(find.text('1 expense'), findsOneWidget);
    expect(
      find.text('Not counted: 1 expense for the whole trip'),
      findsOneWidget,
    );
    // Debts are the trip's, so a day has none to show.
    expect(find.text('Balances'), findsNothing);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('3 expenses'), findsOneWidget);
    expect(find.text('Balances'), findsOneWidget);
  });
}
