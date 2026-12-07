import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/core/native/home_screen_widget.dart';
import 'package:chama_ledger/features/auth/domain/app_lock.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';

/// Keeps what the app asked the widget to show.
final class RecordingHomeScreenWidget implements HomeScreenWidget {
  final shown = <HomeWidgetLines>[];
  int cleared = 0;

  @override
  Future<void> show(HomeWidgetLines lines) async => shown.add(lines);

  @override
  Future<void> clear() async => cleared++;
}

void main() {
  final now = DateTime(2026, 12, 3, 9, 30);
  final en = lookupAppLocalizations(const Locale('en'));
  final sw = lookupAppLocalizations(const Locale('sw'));

  ContributionStanding standing(String name, {int arrears = 0, DateTime? next, int? amount}) => ContributionStanding(
    scheduleId: name,
    scheduleName: name,
    expected: Money.zero,
    paid: Money.zero,
    arrears: Money.ofMinor(arrears),
    advance: Money.zero,
    nextDueOn: next,
    nextDueAmount: amount == null ? null : Money.ofMinor(amount),
  );

  GroupSummary summary(List<ContributionStanding> contributions) {
    const group = Group(
      id: 'g1',
      name: 'Umoja Women Group',
      type: GroupType.chama,
      locale: 'en',
      timezone: 'Africa/Nairobi',
    );
    return GroupSummary(
      group: group,
      membership: Membership(
        id: 'm1',
        memberNo: '0003',
        role: MembershipRole.member,
        status: MembershipStatus.active,
        joinedAt: DateTime(2026),
        group: group,
      ),
      balances: const MemberBalances(
        savings: Money.ofMinor(1200000),
        loans: Money.zero,
        fines: Money.zero,
        merryGoRound: Money.zero,
      ),
      contributions: contributions,
    );
  }

  group('the lines', () {
    // The app loads the date names with its localizations; a plain test loads them itself.
    setUpAll(initializeDateFormatting);

    test('show the savings and the soonest contribution due, in Kiswahili too', () {
      final contributions = [
        standing('Welfare', next: DateTime(2026, 12, 20), amount: 20000),
        standing('Monthly savings', next: DateTime(2026, 12, 5), amount: 100000),
        standing('Ended', next: DateTime(2026, 12, 4), amount: 0),
      ];

      final lines = HomeWidgetLines.fromSummary(summary(contributions), en, hideAmounts: false, now: now);

      expect(lines.title, 'Umoja Women Group');
      expect(lines.balance, 'Savings KES 12,000.00');
      expect(lines.due, 'Monthly savings: KES 1,000.00 by Dec 5');
      expect(lines.updated, 'Updated Dec 3 09:30');
      expect(lines.toData().keys, ['title', 'balance', 'due', 'updated']);

      final kiswahili = HomeWidgetLines.fromSummary(summary(contributions), sw, hideAmounts: false, now: now);
      expect(kiswahili.balance, startsWith('Akiba '));
      expect(kiswahili.due, startsWith('Monthly savings: '));
    });

    test('say what the person is behind by before what comes next, and when nothing is due', () {
      final behind = summary([
        standing('Monthly savings', arrears: 200000, next: DateTime(2026, 12, 5), amount: 100000),
        standing('Welfare', arrears: 5000),
      ]);
      expect(HomeWidgetLines.fromSummary(behind, en, hideAmounts: false, now: now).due, 'Behind by KES 2,050.00');

      expect(HomeWidgetLines.fromSummary(summary([]), en, hideAmounts: false, now: now).due, 'Nothing due');
    });

    test('show no money while the app lock is on', () {
      final lines = HomeWidgetLines.fromSummary(
        summary([standing('Monthly savings', next: DateTime(2026, 12, 5), amount: 100000)]),
        en,
        hideAmounts: true,
        now: now,
      );

      expect(lines.title, 'Umoja Women Group');
      expect(lines.balance, 'Open the app to see your numbers.');
      expect(lines.due, isEmpty);
      expect(lines.toData().values.join(' '), isNot(contains('KES')));
    });
  });

  group('on Android', () {
    const channel = MethodChannel('home_widget');
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'getWidgetData' ? null : true;
      });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );

    test('saves each line and redraws the provider; clearing blanks them', () async {
      const widget = NativeHomeScreenWidget();
      await widget.show(const HomeWidgetLines(title: 'Umoja', balance: 'Savings KES 1.00', due: '', updated: 'now'));

      expect(calls.where((c) => c.method == 'saveWidgetData').map((c) => (c.arguments as Map)['id']), [
        'title',
        'balance',
        'due',
        'updated',
      ]);
      expect((calls.last.arguments as Map)['qualifiedAndroidName'], NativeHomeScreenWidget.provider);

      calls.clear();
      await widget.clear();
      expect(
        calls.where((c) => c.method == 'saveWidgetData').map((c) => (c.arguments as Map)['data']),
        everyElement(isNull),
      );
      expect(calls.last.method, 'updateWidget');
    });

    test('never breaks the app when the plugin is missing', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);

      await expectLater(
        const NativeHomeScreenWidget().show(const HomeWidgetLines(title: 't', balance: 'b', due: 'd', updated: 'u')),
        completes,
      );
    });
  });

  group('the home screen', () {
    late RecordingHomeScreenWidget widget;

    setUp(() async {
      await setUpDemo();
      widget = RecordingHomeScreenWidget();
      await getIt.unregister<HomeScreenWidget>();
      getIt.registerSingleton<HomeScreenWidget>(widget);
    });
    tearDown(getIt.reset);

    testWidgets('sends its numbers to the widget', (tester) async {
      await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
      await tester.pumpAndSettle();

      expect(widget.shown, isNotEmpty);
      expect(widget.shown.last.balance, startsWith('Savings KES '));
    });

    testWidgets('sends no money while the app lock is on', (tester) async {
      await getIt<AppLockSettings>().setEnabled(enabled: true);
      // The demo's phone has no fingerprint or PIN check, so the lock is on but never shown.
      await tester.pumpWidget(const ChamaApp(locale: Locale('en')));
      await tester.pumpAndSettle();

      expect(widget.cleared, greaterThan(0));
      expect(widget.shown.last.balance, 'Open the app to see your numbers.');
    });
  });
}
