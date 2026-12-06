import 'dart:typed_data';

import 'package:chama_ledger/core/result.dart';

/// What a document is (the platform's SPEC §9): the constitution and the by-laws come first.
enum DocumentKind { constitution, bylaws, other }

/// The current version of one of the group's documents (the platform's SPEC §9). Older versions are on the web.
final class GroupDocument {
  const new({
    required this.id,
    required this.kind,
    required this.title,
    required this.version,
    required this.filename,
    required this.sizeBytes,
    this.uploadedBy,
    this.uploadedAt,
  });

  final String id;
  final DocumentKind kind;
  final String title;

  /// 1 for the first upload with this title, then 2, 3…
  final int version;

  /// The name it was uploaded with; its extension says what it is.
  final String filename;
  final int sizeBytes;
  final String? uploadedBy;
  final DateTime? uploadedAt;

  /// A PDF goes to the phone's share sheet; text and Markdown are shown in the app.
  bool get isPdf => filename.toLowerCase().endsWith('.pdf');
}

/// The group's constitution, by-laws and other papers, for every member (the platform's `documents`).
abstract interface class DocumentsRepository {
  /// The current version of each document: the constitution first, then the by-laws, then the rest by title.
  Future<Result<List<GroupDocument>>> list(String groupId);

  /// The file as it was uploaded.
  Future<Result<Uint8List>> download(String groupId, GroupDocument document);
}

/// Hands a PDF to the phone's share sheet, to open in a PDF reader or save (on the web, downloads it).
abstract interface class DocumentSharer {
  Future<void> share(Uint8List bytes, {required String filename});
}
