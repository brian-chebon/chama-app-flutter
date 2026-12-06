import 'dart:async';
import 'dart:convert';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/documents/domain/documents.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The group's constitution, by-laws and other papers, for every member (the platform's SPEC §9). Text and Markdown
/// open in the app; a PDF goes to the phone's share sheet. Officials upload on the web.
class DocumentsPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsCubit>().state;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.documentsTitle)),
      body: switch (groups) {
        GroupsLoaded(:final selected) => _Documents(
          key: ValueKey(selected.group.id),
          groupId: selected.group.id,
          official: selected.role.isOfficial,
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Documents extends StatefulWidget {
  const new({required this.groupId, required this.official, super.key});

  final String groupId;
  final bool official;

  @override
  State<_Documents> createState() => _DocumentsState();
}

class _DocumentsState extends State<_Documents> {
  late Future<Result<List<GroupDocument>>> _documents = getIt<DocumentsRepository>().list(widget.groupId);

  /// The document being fetched, so its row shows progress and a second tap does nothing.
  String? _opening;

  Future<void> _reload() async {
    final next = getIt<DocumentsRepository>().list(widget.groupId);
    setState(() {
      _documents = next;
    });
    await next;
  }

  Future<void> _open(GroupDocument document) async {
    if (_opening != null) {
      return;
    }
    setState(() => _opening = document.id);
    final result = await getIt<DocumentsRepository>().download(widget.groupId, document);
    if (!mounted) {
      return;
    }
    setState(() => _opening = null);

    switch (result) {
      case Err(:final failure):
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.localizedMessage(context.l10n))));
      case Ok(:final value) when document.isPdf:
        await getIt<DocumentSharer>().share(value, filename: document.filename);
      case Ok(:final value):
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) =>
                DocumentReaderPage(title: document.title, text: utf8.decode(value, allowMalformed: true)),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _documents,
    builder: (context, snapshot) => switch (snapshot.data) {
      null => const LoadingView(),
      Err(:final failure) => ErrorView(failure: failure, onRetry: () => unawaited(_reload())),
      Ok(:final value) => RefreshIndicator(onRefresh: _reload, child: _list(context, value)),
    },
  );

  Widget _list(BuildContext context, List<GroupDocument> documents) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (documents.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(l10n.documentsEmpty)),
        for (final document in documents)
          ListTile(
            leading: Icon(document.isPdf ? Icons.picture_as_pdf_outlined : Icons.description_outlined),
            title: Text(document.title),
            subtitle: Text(
              l10n.documentsDetails(_kind(l10n, document.kind), document.version, _size(document.sizeBytes)),
            ),
            trailing: _opening == document.id
                ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(document.isPdf ? Icons.ios_share : Icons.chevron_right),
            onTap: () => unawaited(_open(document)),
          ),
        if (widget.official)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(l10n.documentsUploadOnWeb, style: theme.textTheme.bodySmall),
          ),
      ],
    );
  }

  static String _kind(AppLocalizations l10n, DocumentKind kind) => switch (kind) {
    DocumentKind.constitution => l10n.documentsKindConstitution,
    DocumentKind.bylaws => l10n.documentsKindBylaws,
    DocumentKind.other => l10n.documentsKindOther,
  };

  static String _size(int bytes) =>
      bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// A text or Markdown document, as plain text the reader can select and enlarge.
class DocumentReaderPage extends StatelessWidget {
  const new({required this.title, required this.text, super.key});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(text, style: Theme.of(context).textTheme.bodyLarge),
      ),
    ),
  );
}
