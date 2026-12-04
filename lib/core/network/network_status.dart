import 'package:connectivity_plus/connectivity_plus.dart';

/// Whether the phone has a network connection at all.
///
/// A port, so tests and the demo don't need the plugin. "Online" only means there is a link (Wi-Fi, mobile data); it
/// doesn't prove the platform is reachable, so requests still handle network errors.
abstract interface class NetworkStatus {
  /// True when there is some connection.
  Future<bool> get isOnline;

  /// Emits whenever the phone goes online (true) or offline (false). Sync uses it to send the outbox as soon as the
  /// signal returns (SPEC §4).
  Stream<bool> get changes;
}

/// [NetworkStatus] from the connectivity_plus plugin.
final class DeviceNetworkStatus implements NetworkStatus {
  new([Connectivity? connectivity]) : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> get isOnline async => _hasLink(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get changes => _connectivity.onConnectivityChanged.map(_hasLink).distinct();

  static bool _hasLink(List<ConnectivityResult> results) => results.any((result) => result != ConnectivityResult.none);
}
