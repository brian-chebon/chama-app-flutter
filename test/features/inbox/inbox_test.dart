import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/inbox/data/inbox_repositories.dart';
import 'package:chama_ledger/features/inbox/domain/inbox.dart';
import 'package:chama_ledger/features/inbox/presentation/inbox_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';
import '../../support/fake_http.dart';

void main() {
  group('the platform contract', () {
    late FakeHttpAdapter http;
    late ApiInboxRepository inbox;

    setUp(() {
      http = FakeHttpAdapter();
      inbox = ApiInboxRepository(Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http);
    });

    test('reads the messages with their group, path and the unread count', () async {
      http.replyFixture(200, 'notifications.index');

      final result = await inbox.messages();
      final value = (result as Ok<({List<InboxMessage> messages, int unread})>).value;

      expect(http.requests.single.path, 'me/notifications');
      expect(value.unread, 4);
      final fine = value.messages.firstWhere((m) => m.type == 'fine_charged');
      expect(fine.groupName, 'Umoja Women Group');
      expect(fine.path, '/fines');
      expect(fine.readAt, isNull);
    });

    test('marks some or all read', () async {
      http
        ..reply(200, {
          'data': {'unread': 3},
        })
        ..reply(200, {
          'data': {'unread': 0},
        });

      expect(await inbox.markRead(['a']), isA<Ok<int>>().having((r) => r.value, 'unread', 3));
      expect(http.requests.first.data, {
        'ids': ['a'],
      });
      expect(await inbox.markRead(), isA<Ok<int>>().having((r) => r.value, 'unread', 0));
      expect(http.requests.last.data, <String, Object?>{});
    });
  });

  group('the page', () {
    setUp(setUpDemo);

    // The demo's fakes answer after 400 ms, and nothing animates while a list is shown, so move the clock on.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    tearDown(getIt.reset);

    testWidgets('lists the messages, unread first in bold, and marks them all read', (tester) async {
      await tester.pumpApp(const InboxPage());
      await settle(tester);

      expect(find.textContaining('Fine of KES 100.00'), findsOneWidget);
      expect(find.byIcon(Icons.mark_email_unread), findsNWidgets(2));

      await tester.tap(find.byTooltip('Mark all read'));
      await settle(tester);
      expect(find.byIcon(Icons.mark_email_unread), findsNothing);
    });

    testWidgets('the bell shows how many are unread', (tester) async {
      await tester.pumpApp(const InboxBell());
      await settle(tester);

      expect(find.byTooltip('2 unread messages'), findsOneWidget);
    });
  });
}
