import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/realtime/realtime.dart';
import 'package:material_ui/material_ui.dart';

/// The app's [Realtime], or none where the app's services aren't set up (some widget tests).
Realtime get appRealtime => getIt.isRegistered<Realtime>() ? getIt<Realtime>() : const NoRealtime();

/// Calls [onEvent] while this widget is on screen, when an event named in [groupEvents] arrives on [groupId]'s channel
/// or one in [mineEvents] on the person's own. A burst (the treasurer recording ten payments) makes one call after
/// [quiet]. Screens use it to fetch again: the events say what changed, not what it now is.
class LiveRefresh extends StatefulWidget {
  const new({
    required this.onEvent,
    required this.child,
    this.groupId,
    this.groupEvents = const {},
    this.mineEvents = const {},
    this.quiet = const Duration(milliseconds: 400),
    this.realtime,
    super.key,
  });

  final String? groupId;
  final Set<String> groupEvents;
  final Set<String> mineEvents;
  final void Function() onEvent;
  final Duration quiet;
  final Widget child;

  /// For tests; the app's [appRealtime] otherwise.
  final Realtime? realtime;

  @override
  State<LiveRefresh> createState() => _LiveRefreshState();
}

class _LiveRefreshState extends State<LiveRefresh> {
  final _subscriptions = <StreamSubscription<RealtimeEvent>>[];
  Timer? _quiet;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(LiveRefresh old) {
    super.didUpdateWidget(old);
    if (old.groupId != widget.groupId || old.realtime != widget.realtime) {
      _stop();
      _listen();
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _listen() {
    final realtime = widget.realtime ?? appRealtime;
    if (widget.groupId case final groupId? when widget.groupEvents.isNotEmpty) {
      _subscriptions.add(realtime.group(groupId).where((e) => widget.groupEvents.contains(e.name)).listen(_heard));
    }
    if (widget.mineEvents.isNotEmpty) {
      _subscriptions.add(realtime.mine().where((e) => widget.mineEvents.contains(e.name)).listen(_heard));
    }
  }

  void _stop() {
    _quiet?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  void _heard(RealtimeEvent _) {
    _quiet?.cancel();
    _quiet = Timer(widget.quiet, () {
      if (mounted) {
        widget.onEvent();
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// "Live" while the connection is open, for screens that update by themselves (the meeting board). Nothing otherwise.
class LiveChip extends StatelessWidget {
  const new({super.key, this.realtime});

  final Realtime? realtime;

  @override
  Widget build(BuildContext context) => StreamBuilder<RealtimeStatus>(
    stream: (realtime ?? appRealtime).status,
    builder: (context, snapshot) => snapshot.data == RealtimeStatus.connected
        ? Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Chip(
              avatar: const Icon(Icons.circle, size: 10, color: Colors.green),
              label: Text(context.l10n.liveUpdates),
              visualDensity: VisualDensity.compact,
            ),
          )
        : const SizedBox.shrink(),
  );
}
