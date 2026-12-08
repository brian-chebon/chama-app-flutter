import 'dart:async';

import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/app/router.dart';
import 'package:chama_ledger/core/errors/failure_message.dart';
import 'package:chama_ledger/core/l10n/l10n.dart';
import 'package:chama_ledger/core/result.dart';
import 'package:chama_ledger/features/auth/presentation/app_lock_cubit.dart';
import 'package:chama_ledger/features/auth/presentation/auth_bloc.dart';
import 'package:chama_ledger/features/settings/domain/account.dart';
import 'package:chama_ledger/features/settings/presentation/display_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Settings (SPEC §3.12): language and theme, the app lock, which messages come by which channel, the phones signed in, where to download
/// a copy of one's data, and sign out.
class SettingsPage extends StatefulWidget {
  const new({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final AccountRepository _account = getIt<AccountRepository>();
  NotificationChoices? _choices;
  List<SignedInDevice>? _devices;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final (choices, devices) = (await _account.notificationChoices(), await _account.devices());
    if (!mounted) {
      return;
    }
    setState(() {
      _choices = switch (choices) {
        Ok(:final value) => value,
        Err() => const {},
      };
      _devices = switch (devices) {
        Ok(:final value) => value,
        Err() => const [],
      };
    });
  }

  Future<void> _choose(String kind, String channel, {required bool on}) async {
    final before = _choices;
    setState(() {
      _choices = {
        ...?before,
        kind: {...?before?[kind], channel: on},
      };
    });
    final saved = await _account.saveNotificationChoices({
      kind: {channel: on},
    });
    if (!mounted) {
      return;
    }
    switch (saved) {
      case Ok(:final value):
        setState(() => _choices = value);
      case Err(:final failure):
        setState(() => _choices = before);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.localizedMessage(context.l10n))));
    }
  }

  Future<void> _signOut(SignedInDevice device) async {
    final result = await _account.signOut(device);
    if (!mounted) {
      return;
    }
    if (result case Err(:final failure)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.localizedMessage(context.l10n))));
      return;
    }
    setState(() => _devices = [...?_devices?.where((d) => d.id != device.id)]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final lock = context.watch<AppLockCubit>().state;
    final display = context.watch<DisplayCubit>().state;
    final choices = _choices;
    final devices = _devices;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Semantics(
        header: true,
        child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          heading(l10n.settingsDisplay),
          // The picker gets a line of its own, full width, so a long choice still fits at large text sizes.
          ListTile(
            title: Text(l10n.settingsLanguage),
            subtitle: DropdownButton<String?>(
              isExpanded: true,
              value: display.languageCode,
              onChanged: (code) => unawaited(context.read<DisplayCubit>().setLanguage(code)),
              items: [
                DropdownMenuItem(child: Text(l10n.settingsFollowPhone)),
                // Each language in its own name, so it can be found from any language.
                const DropdownMenuItem(value: 'en', child: Text('English')),
                const DropdownMenuItem(value: 'sw', child: Text('Kiswahili')),
              ],
            ),
          ),
          // The picker gets a line of its own, full width, so a long choice still fits at large text sizes.
          ListTile(
            title: Text(l10n.settingsTheme),
            subtitle: DropdownButton<ThemeMode>(
              isExpanded: true,
              value: display.themeMode,
              onChanged: (mode) => unawaited(context.read<DisplayCubit>().setThemeMode(mode ?? ThemeMode.system)),
              items: [
                DropdownMenuItem(value: ThemeMode.system, child: Text(l10n.settingsFollowPhone)),
                DropdownMenuItem(value: ThemeMode.light, child: Text(l10n.settingsThemeLight)),
                DropdownMenuItem(value: ThemeMode.dark, child: Text(l10n.settingsThemeDark)),
              ],
            ),
          ),
          // Offered only on a phone that can check its owner.
          if (lock case AppLockUnlocked(available: true, :final enabled)) ...[
            heading(l10n.settingsSecurity),
            SwitchListTile(
              title: Text(l10n.appLockSetting),
              value: enabled,
              onChanged: (on) =>
                  unawaited(context.read<AppLockCubit>().setEnabled(enabled: on, reason: l10n.appLockEnableReason)),
            ),
          ],
          heading(l10n.settingsNotifications),
          if (choices == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final MapEntry(key: kind, value: channels) in choices.entries) ...[
              ListTile(dense: true, title: Text(_kindLabel(l10n, kind), style: theme.textTheme.labelLarge)),
              for (final MapEntry(key: channel, value: on) in channels.entries)
                SwitchListTile(
                  dense: true,
                  title: Text(_channelLabel(l10n, channel)),
                  value: on,
                  onChanged: (value) => unawaited(_choose(kind, channel, on: value)),
                ),
            ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l10n.settingsInboxAlwaysOn, style: theme.textTheme.bodySmall),
          ),
          heading(l10n.settingsDevices),
          if (devices == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final device in devices)
              ListTile(
                leading: const Icon(Icons.smartphone),
                title: Text(device.name),
                subtitle: Text(
                  device.current
                      ? l10n.settingsThisPhone
                      : device.lastUsedAt == null
                      ? l10n.settingsNotUsedYet
                      : l10n.settingsLastUsed(MaterialLocalizations.of(context).formatMediumDate(device.lastUsedAt!)),
                ),
                trailing: device.current
                    ? null
                    : TextButton(onPressed: () => unawaited(_signOut(device)), child: Text(l10n.settingsSignOutPhone)),
              ),
          heading(l10n.settingsYourData),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l10n.settingsDownloadData, style: theme.textTheme.bodyMedium),
          ),
          ListTile(
            title: Text(l10n.closeAccountTitle, style: TextStyle(color: theme.colorScheme.error)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => unawaited(context.push(Routes.closeAccount)),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: Text(l10n.signOut),
              onPressed: () => context.read<AuthBloc>().add(const AuthSignOutRequested()),
            ),
          ),
        ],
      ),
    );
  }

  static String _kindLabel(AppLocalizations l10n, String kind) => switch (kind) {
    'payment_confirmed' => l10n.notifyPaymentConfirmed,
    'contribution_reminder' => l10n.notifyContributionReminder,
    'approval_needed' => l10n.notifyApprovalNeeded,
    'fine_charged' => l10n.notifyFineCharged,
    'meeting_scheduled' => l10n.notifyMeetingScheduled,
    'guarantee_called' => l10n.notifyGuaranteeCalled,
    'monthly_note' => l10n.notifyMonthlyNote,
    _ => kind,
  };

  static String _channelLabel(AppLocalizations l10n, String channel) => switch (channel) {
    'push' => l10n.channelPush,
    'sms' => l10n.channelSms,
    'mail' => l10n.channelMail,
    _ => channel,
  };
}
