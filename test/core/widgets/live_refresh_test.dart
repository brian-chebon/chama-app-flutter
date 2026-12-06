import 'dart:async';

import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/widgets/live_refresh.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

final class _Realtime implements Realtime {
  final groups = <String, StreamController<RealtimeEvent>>{};
  final mineController = StreamController<RealtimeEvent>.broadcast();

  @override
  Stream<RealtimeEvent> group(String groupId) =>
      groups.putIfAbsent(groupId, StreamController<RealtimeEvent>.broadcast).stream;

  @override
  Stream<RealtimeEvent> mine() => mineController.stream;

  @override
  Stream<RealtimeStatus> get status => Stream.value(RealtimeStatus.connected);

  @override
  Future<void> forget() async {}

  @override
  void pause() {}

  @override
  void resume() {}

  bool listening(String groupId) => groups[groupId]?.hasListener ?? false;
}

void main() {
  late _Realtime realtime;
  late int calls;

  setUp(() {
    realtime = _Realtime();
    calls = 0;
  });

  Widget subject(String groupId) => LiveRefresh(
    realtime: realtime,
    groupId: groupId,
    groupEvents: const {'ContributionRecorded'},
    mineEvents: const {'PaymentConfirmed'},
    onEvent: () => calls++,
    child: const SizedBox(),
  );

  testWidgets('one call after a burst, and only for the events asked for', (tester) async {
    await tester.pumpWidget(subject('g1'));

    for (var i = 0; i < 5; i++) {
      realtime.groups['g1']!.add(const RealtimeEvent('private-group.g1', 'ContributionRecorded', {}));
    }
    realtime.groups['g1']!.add(const RealtimeEvent('private-group.g1', 'MeetingUpdated', {}));
    await tester.pump(const Duration(milliseconds: 399));
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, 1);

    realtime.mineController.add(const RealtimeEvent('private-user.7', 'PaymentConfirmed', {}));
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, 2);
  });

  testWidgets('follows a group switch, and stops listening when it leaves the screen', (tester) async {
    await tester.pumpWidget(subject('g1'));
    expect(realtime.listening('g1'), isTrue);

    await tester.pumpWidget(subject('g2'));
    expect(realtime.listening('g1'), isFalse);
    expect(realtime.listening('g2'), isTrue);

    await tester.pumpWidget(const SizedBox());
    expect(realtime.listening('g2'), isFalse);
    expect(realtime.mineController.hasListener, isFalse);
  });

  testWidgets('the Live chip shows while connected, in Kiswahili too', (tester) async {
    await tester.pumpApp(
      Scaffold(body: LiveChip(realtime: realtime)),
      language: 'sw',
    );
    await tester.pump();

    expect(find.text('Moja kwa moja'), findsOneWidget);
  });

  testWidgets('no chip when live updates are off', (tester) async {
    await tester.pumpApp(const Scaffold(body: LiveChip(realtime: NoRealtime())));
    await tester.pump();

    expect(find.byType(Chip), findsNothing);
  });
}
