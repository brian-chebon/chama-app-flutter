import 'dart:convert';
import 'dart:typed_data';

import 'package:chama_ledger/core/demo/fake_repository.dart';
import 'package:chama_ledger/core/network/problem.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/documents/domain/documents.dart';
import 'package:dio/dio.dart';
import 'package:printing/printing.dart';

/// [DocumentsRepository] over the platform's `groups/{g}/documents` and their downloads.
final class ApiDocumentsRepository implements DocumentsRepository {
  new(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<GroupDocument>>> list(String groupId) => guard(() async {
    final rows = dataOf<List<Object?>>(await _dio.get<Object?>('${_base(groupId)}/documents'));

    return [
      for (final row in rows)
        switch (row) {
          final Map<String, dynamic> d => documentFromJson(d),
          _ => throw const FormatException('Bad document row'),
        },
    ];
  });

  @override
  Future<Result<Uint8List>> download(String groupId, GroupDocument document) => guard(() async {
    final response = await _dio.get<List<int>>(
      '${_base(groupId)}/documents/${Uri.encodeComponent(document.id)}/download',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  });

  static String _base(String groupId) => 'groups/${Uri.encodeComponent(groupId)}';
}

/// One row of `GET documents`. A kind the app doesn't know yet is shown as "other".
GroupDocument documentFromJson(Map<String, dynamic> json) => GroupDocument(
  id: json['id'] as String,
  kind: DocumentKind.values.asNameMap()[json['kind']] ?? DocumentKind.other,
  title: json['title'] as String,
  version: json['version'] as int,
  filename: json['filename'] as String,
  sizeBytes: json['size_bytes'] as int,
  uploadedBy: json['uploaded_by'] as String?,
  uploadedAt: switch (json['uploaded_at']) {
    final String at => DateTime.parse(at),
    _ => null,
  },
);

/// The demo's documents: a fictional constitution (amended once) and a fines by-law, as text.
final class FakeDocumentsRepository extends FakeRepository implements DocumentsRepository {
  new({super.latency});

  static final _documents = <(GroupDocument, String)>[
    (
      GroupDocument(
        id: 'demo-document-1',
        kind: DocumentKind.constitution,
        title: 'Constitution',
        version: 2,
        filename: 'constitution.md',
        sizeBytes: utf8.encode(_constitution).length,
        uploadedBy: 'Zawadi Mfano',
        uploadedAt: DateTime.utc(2026, 1, 10, 8),
      ),
      _constitution,
    ),
    (
      GroupDocument(
        id: 'demo-document-2',
        kind: DocumentKind.bylaws,
        title: 'Fines',
        version: 1,
        filename: 'fines.md',
        sizeBytes: utf8.encode(_fines).length,
        uploadedBy: 'Zawadi Mfano',
        uploadedAt: DateTime.utc(2026, 8, 3, 8),
      ),
      _fines,
    ),
  ];

  /// Each demo document's title and text, for the demo's answers to questions (FakeAskRepository).
  static Iterable<(String, String)> get demoTexts => [
    for (final (d, text) in _documents) ('${d.title} (version ${d.version})', text),
  ];

  @override
  Future<Result<List<GroupDocument>>> list(String groupId) => respond(() => Ok([for (final (d, _) in _documents) d]));

  @override
  Future<Result<Uint8List>> download(String groupId, GroupDocument document) => respond(
    () => found(switch (_documents.where((d) => d.$1.id == document.id)) {
      final matches when matches.isNotEmpty => utf8.encode(matches.first.$2),
      _ => null,
    }),
  );

  static const _constitution = '''
# Constitution of the demo chama

A fictional group. Adopted at the first general meeting; amended a year later.

## Contributions

Each member saves KES 500 a month, paid by the 1st, and pays KES 1,000 a month into the merry-go-round, paid by the 15th.

## Meetings

The group meets once a month. A meeting can decide only if at least half of the members are present.

## Loans

A member may borrow up to three times their savings, repaid within 6 months at 1% a month on the balance, with two guarantors.

A member of at least 3 months may take an emergency loan of up to their savings, repaid within 3 months.
''';

  static const _fines = '''
# By-law: fines

A member who misses a monthly meeting without sending an apology before it starts is fined KES 200.
''';
}

/// Opens printing's share sheet with the PDF.
final class PrintingDocumentSharer implements DocumentSharer {
  @override
  Future<void> share(Uint8List bytes, {required String filename}) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }
}

/// Records what it was asked to share: for widget tests, where printing's platform call never answers.
final class FakeDocumentSharer implements DocumentSharer {
  final shared = <(String, int)>[];

  @override
  Future<void> share(Uint8List bytes, {required String filename}) async => shared.add((filename, bytes.length));
}
