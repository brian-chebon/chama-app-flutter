import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/core/widgets/empty_view.dart';
import 'package:chama_ledger/core/widgets/error_view.dart';
import 'package:chama_ledger/core/widgets/live_refresh.dart';
import 'package:chama_ledger/core/widgets/loading_view.dart';
import 'package:chama_ledger/features/groups/presentation/groups_cubit.dart';
import 'package:chama_ledger/features/inbox/domain/inbox.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The inbox (SPEC §3.10): messages from every group, newest first. Opening one marks it read, switches to its group
/// and goes where it points.
class InboxPage extends StatefulWidget {
  const new({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  late Future<Result<({List<InboxMessage> messages, int unread})>> _inbox = getIt<InboxRepository>().messages();

  Future<void> _reload() async {
    final next = getIt<InboxRepository>().messages();
    setState(() {
      _inbox = next;
    });
    await next;
  }

  Future<void> _open(InboxMessage message) async {
    final groups = context.read<GroupsCubit>();
    final router = GoRouter.of(context);
    if (message.readAt == null) {
      unawaited(getIt<InboxRepository>().markRead([message.id]));
    }
    if (message.groupId case final groupId?) {
      groups.select(groupId);
    }
    await router.push(message.path);
    if (mounted) {
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.inboxTitle),
        actions: [
          // An icon, so a long title still fits beside it at large text sizes; the tooltip names it for TalkBack.
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: l10n.inboxMarkAllRead,
            onPressed: () async {
              await getIt<InboxRepository>().markRead();
              await _reload();
            },
          ),
        ],
      ),
      body: FutureBuilder(
        future: _inbox,
        builder: (context, snapshot) => switch (snapshot.data) {
          null => const LoadingView(),
          Err(:final failure) => ErrorView(failure: failure, onRetry: () => unawaited(_reload())),
          Ok(:final value) when value.messages.isEmpty => EmptyView(icon: Icons.inbox, title: l10n.inboxEmpty),
          Ok(:final value) => RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              children: [
                for (final message in value.messages)
                  ListTile(
                    leading: Icon(message.readAt == null ? Icons.mark_email_unread : Icons.drafts_outlined),
                    title: Text(
                      message.groupName == null ? message.title : '${message.groupName}: ${message.title}',
                      style: message.readAt == null ? const TextStyle(fontWeight: FontWeight.bold) : null,
                    ),
                    subtitle: Text(message.body),
                    trailing: Text(MaterialLocalizations.of(context).formatShortMonthDay(message.createdAt.toLocal())),
                    onTap: () => unawaited(_open(message)),
                  ),
              ],
            ),
          ),
        },
      ),
    );
  }
}

/// The home app bar's bell, with how many messages are unread.
class InboxBell extends StatefulWidget {
  const new({super.key});

  @override
  State<InboxBell> createState() => _InboxBellState();
}

class _InboxBellState extends State<InboxBell> {
  late Future<Result<({List<InboxMessage> messages, int unread})>> _inbox = getIt<InboxRepository>().messages();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    // A new message on the person's own channel (SPEC §15) fetches the count again.
    return LiveRefresh(
      mineEvents: const {RealtimeEvent.inboxMessage},
      onEvent: () => setState(() => _inbox = getIt<InboxRepository>().messages()),
      child: FutureBuilder(
        future: _inbox,
        builder: (context, snapshot) {
          final unread = switch (snapshot.data) {
            Ok(:final value) => value.unread,
            _ => 0,
          };
          return IconButton(
            tooltip: unread > 0 ? l10n.inboxUnread(unread) : l10n.inboxTitle,
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_outlined),
            ),
            onPressed: () async {
              await context.push('/inbox');
              if (mounted) {
                setState(() {
                  _inbox = getIt<InboxRepository>().messages();
                });
              }
            },
          );
        },
      ),
    );
  }
}
