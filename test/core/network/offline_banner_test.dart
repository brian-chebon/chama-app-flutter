import 'dart:async';

import 'package:chama_ledger/core/network/network_status.dart';
import 'package:chama_ledger/core/network/offline_banner.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final class _Status implements NetworkStatus {
  new(this.online);

  bool online;
  final _changes = StreamController<bool>.broadcast(sync: true);

  void set(bool value) {
    online = value;
    _changes.add(value);
  }

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get changes => _changes.stream;
}

void main() {
  testWidgets('shows while the phone is offline, in both languages', (tester) async {
    final status = _Status(false);
    await tester.pumpApp(OfflineBanner(status: status), language: 'sw');
    await tester.pump();

    expect(find.textContaining('Uko nje ya mtandao'), findsOneWidget);

    status.set(true);
    await tester.pump();
    expect(find.textContaining('Uko nje ya mtandao'), findsNothing);

    status.set(false);
    await tester.pump();
    expect(find.textContaining('Uko nje ya mtandao'), findsOneWidget);
  });

  testWidgets('shows nothing without a network status (the demo)', (tester) async {
    await tester.pumpApp(const OfflineBanner(status: null));

    expect(find.byType(OfflineBanner), findsOneWidget);
    expect(find.textContaining('offline'), findsNothing);
  });
}
