import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/money/money.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

/// What the home-screen widget shows (app SPEC §3.13): the group, the person's savings, and the next contribution due
/// or what they are behind by. The app writes finished lines in the person's language; the Android widget only draws
/// them (`ChamaWidgetProvider.kt`, docs/native.md).
@immutable
final class HomeWidgetLines {
  const new({required this.title, required this.balance, required this.due, required this.updated});

  /// The lines for [summary], as of [now]. With [hideAmounts] (the app lock is on) the widget names the group and
  /// shows no money, so a locked phone's home screen gives nothing away.
  factory fromSummary(GroupSummary summary, AppLocalizations l10n, {required bool hideAmounts, required DateTime now}) {
    String format(Money amount) => amount.format(locale: l10n.localeName);
    final updated = l10n.widgetUpdated(DateFormat.MMMd(l10n.localeName).add_Hm().format(now));
    if (hideAmounts) {
      return HomeWidgetLines(title: summary.group.name, balance: l10n.widgetLocked, due: '', updated: updated);
    }

    final behind = summary.contributions.fold(Money.zero, (sum, c) => sum + c.arrears);
    final next = summary.contributions
        .where((c) => c.nextDueOn != null && (c.nextDueAmount?.isPositive ?? false))
        .fold<ContributionStanding?>(
          null,
          (soonest, c) => soonest == null || c.nextDueOn!.isBefore(soonest.nextDueOn!) ? c : soonest,
        );

    return HomeWidgetLines(
      title: summary.group.name,
      balance: l10n.widgetSavings(format(summary.balances.savings)),
      due: switch (next) {
        _ when behind.isPositive => l10n.widgetBehind(format(behind)),
        final c? => l10n.widgetNextDue(
          c.scheduleName,
          format(c.nextDueAmount!),
          DateFormat.MMMd(l10n.localeName).format(c.nextDueOn!),
        ),
        null => l10n.widgetNothingDue,
      },
      updated: updated,
    );
  }

  final String title;
  final String balance;
  final String due;
  final String updated;

  /// The keys `ChamaWidgetProvider.kt` reads.
  Map<String, String> toData() => {'title': title, 'balance': balance, 'due': due, 'updated': updated};

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetLines &&
      other.title == title &&
      other.balance == balance &&
      other.due == due &&
      other.updated == updated;

  @override
  int get hashCode => Object.hash(title, balance, due, updated);

  @override
  String toString() => 'HomeWidgetLines($title | $balance | $due | $updated)';
}

/// The phone's home-screen widget. [NativeHomeScreenWidget] on Android; [NoHomeScreenWidget] elsewhere.
abstract interface class HomeScreenWidget {
  /// Draws [lines] on every copy of the widget the person has placed.
  Future<void> show(HomeWidgetLines lines);

  /// Back to "Open Chama Ledger", for signing out: the next person never sees the last one's numbers.
  Future<void> clear();
}

/// Writes the lines to home_widget's storage and asks Android to redraw `ChamaWidgetProvider`.
final class NativeHomeScreenWidget implements HomeScreenWidget {
  const new();

  static const provider = 'io.github.brianchebon.chama_ledger.ChamaWidgetProvider';

  static const _keys = ['title', 'balance', 'due', 'updated'];

  @override
  Future<void> show(HomeWidgetLines lines) => _quietly(() async {
    for (final MapEntry(:key, :value) in lines.toData().entries) {
      await HomeWidget.saveWidgetData<String>(key, value);
    }
    await HomeWidget.updateWidget(qualifiedAndroidName: provider);
  });

  @override
  Future<void> clear() => _quietly(() async {
    for (final key in _keys) {
      await HomeWidget.saveWidgetData<String>(key, null);
    }
    await HomeWidget.updateWidget(qualifiedAndroidName: provider);
  });

  /// The widget is a convenience: a phone without it (or a test without the plugin) never breaks the app.
  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } on MissingPluginException {
      // No plugin: a test, or a platform the widget doesn't exist on.
    } on PlatformException catch (e) {
      debugPrint('Home-screen widget not updated: ${e.message}');
    }
  }
}

/// The web, desktop and iOS until its WidgetKit extension exists.
final class NoHomeScreenWidget implements HomeScreenWidget {
  const new();

  @override
  Future<void> show(HomeWidgetLines lines) async {}

  @override
  Future<void> clear() async {}
}
