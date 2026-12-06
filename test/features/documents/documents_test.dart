import 'dart:convert';
import 'dart:typed_data';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/errors/failure.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/documents/data/documents_repositories.dart';
import 'package:chama_ledger/features/documents/domain/documents.dart';
import 'package:chama_ledger/features/documents/presentation/documents_page.dart';
import 'package:chama_ledger/features/groups/domain/groups.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_app.dart';
import '../../helpers/pump_app.dart';
import '../../support/fake_http.dart';

// The group's documents (the platform's SPEC §9): listed for every member, text read in the app, PDFs shared.
void main() {
  group('the platform contract', () {
    late FakeHttpAdapter http;
    late ApiDocumentsRepository documents;

    setUp(() {
      http = FakeHttpAdapter();
      documents = ApiDocumentsRepository(
        Dio(BaseOptions(baseUrl: 'https://chama.example/api/v1/'))..httpClientAdapter = http,
      );
    });

    test("reads the platform's documented list", () async {
      http.replyFixture(200, 'documents.index');

      final list = ((await documents.list('g1')) as Ok<List<GroupDocument>>).value;

      expect(http.requests.single.path, 'groups/g1/documents');
      expect(list.map((d) => (d.kind, d.title, d.version)), [
        (DocumentKind.constitution, 'Constitution', 2),
        (DocumentKind.bylaws, 'Fines and lateness', 1),
      ]);
      expect(list.first.filename, 'constitution-2026.txt');
      expect(list.first.isPdf, isFalse);
      expect(list.first.uploadedBy, 'Neema Mfano');
      expect(list.first.uploadedAt, DateTime.utc(2026, 4, 11, 6));
    });

    test('takes a kind it does not know as other', () {
      final json = {
        'id': 'd1',
        'kind': 'policy',
        'title': 'Records policy',
        'version': 1,
        'filename': 'Policy.PDF',
        'size_bytes': 10,
        'uploaded_by': null,
        'uploaded_at': null,
      };

      final document = documentFromJson(json);

      expect(document.kind, DocumentKind.other);
      expect(document.isPdf, isTrue);
    });

    test('downloads the file as bytes', () async {
      http.replyBytes(200, [37, 80, 68, 70], contentType: 'application/pdf');
      const document = GroupDocument(
        id: 'd/1',
        kind: DocumentKind.other,
        title: 'Policy',
        version: 1,
        filename: 'policy.pdf',
        sizeBytes: 4,
      );

      final bytes = ((await documents.download('g1', document)) as Ok).value;

      expect(http.requests.single.path, 'groups/g1/documents/d%2F1/download');
      expect(http.requests.single.responseType, ResponseType.bytes);
      expect(bytes, [37, 80, 68, 70]);
    });
  });

  group('the page', () {
    late FakeDocumentSharer sharer;

    setUp(() async {
      await setUpDemo();
      await getIt.unregister<DocumentSharer>();
      getIt.registerSingleton<DocumentSharer>(sharer = FakeDocumentSharer());
    });
    tearDown(getIt.reset);

    Future<void> pumpDocuments(WidgetTester tester, {String language = 'en'}) async {
      final groups = GroupsCubit(getIt<GroupsRepository>());
      await tester.runAsync(groups.load);
      await tester.pumpApp(
        BlocProvider.value(value: groups, child: const DocumentsPage()),
        language: language,
      );
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('lists the constitution first, in Kiswahili too', (tester) async {
      for (final language in languages.reversed) {
        await pumpDocuments(tester, language: language);
        expect(tester.takeException(), isNull);
      }

      // The last language pumped is English.
      expect(find.text('Constitution'), findsOneWidget);
      expect(find.text('Constitution · version 2 · 1 KB'), findsOneWidget);
      expect(find.text('Fines'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Constitution')).dy, lessThan(tester.getTopLeft(find.text('Fines')).dy));
    });

    testWidgets('opens a text document in the app', (tester) async {
      await pumpDocuments(tester);

      await tester.tap(find.text('Fines'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentReaderPage), findsOneWidget);
      expect(find.textContaining('fined KES 200'), findsOneWidget);
      expect(sharer.shared, isEmpty);
    });

    testWidgets('hands a PDF to the share sheet', (tester) async {
      await getIt.unregister<DocumentsRepository>();
      getIt.registerSingleton<DocumentsRepository>(_OnePdf());
      await pumpDocuments(tester);

      await tester.tap(find.text('Loan policy'));
      await tester.pumpAndSettle();

      expect(sharer.shared, [('loan-policy.pdf', 4)]);
      expect(find.byType(DocumentReaderPage), findsNothing);
    });

    testWidgets('says so when the file cannot be fetched', (tester) async {
      await pumpDocuments(tester);
      (getIt<DocumentsRepository>() as FakeDocumentsRepository).failure = const NetworkFailure();

      await tester.tap(find.text('Fines'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      expect(find.text("Can't reach the server. Check your connection, then try again."), findsOneWidget);
      expect(find.byType(DocumentReaderPage), findsNothing);
    });
  });
}

/// One PDF, for the share path.
final class _OnePdf implements DocumentsRepository {
  static const _pdf = GroupDocument(
    id: 'p1',
    kind: DocumentKind.other,
    title: 'Loan policy',
    version: 1,
    filename: 'loan-policy.pdf',
    sizeBytes: 4,
  );

  @override
  Future<Result<List<GroupDocument>>> list(String groupId) async => const Ok([_pdf]);

  @override
  Future<Result<Uint8List>> download(String groupId, GroupDocument document) async =>
      Ok(Uint8List.fromList(utf8.encode('%PDF')));
}
