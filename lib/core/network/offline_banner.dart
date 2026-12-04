import 'dart:async';

import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/network/network_status.dart';
import 'package:material_ui/material_ui.dart';

/// A strip that says the phone is offline (app SPEC §3, item 2), and nothing when it is online or when [status] is
/// null (the demo, which needs no network).
class OfflineBanner extends StatefulWidget {
  const new({required this.status, super.key});

  final NetworkStatus? status;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  var _online = true;
  StreamSubscription<bool>? _changes;

  @override
  void initState() {
    super.initState();
    final status = widget.status;
    if (status != null) {
      unawaited(status.isOnline.then((online) => mounted ? setState(() => _online = online) : null));
      _changes = status.changes.listen((online) => setState(() => _online = online));
    }
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_online) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: scheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.cloud_off_outlined, color: scheme.onSecondaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(context.l10n.offlineBanner, style: TextStyle(color: scheme.onSecondaryContainer)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
