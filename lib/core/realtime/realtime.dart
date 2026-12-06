import 'dart:async';

/// Live updates from the platform (platform SPEC §15, ADR 0013 there).
///
/// Events are signals: an id and a status or counts. A screen that hears one fetches the details through the API,
/// where the platform decides what this person may see. Nothing depends on them arriving: the pay screen still polls
/// and every screen is right on its next load, so live updates only make the app feel quicker.
abstract interface class Realtime {
  /// Events about one group (`private-group.{id}`): `MeetingUpdated`, `ContributionRecorded`. Listening opens the
  /// connection and joins the channel; the last listener leaving the channel leaves it.
  Stream<RealtimeEvent> group(String groupId);

  /// Events for the signed-in person (`private-user.{id}`): `PaymentConfirmed`, `PaymentFailed` and new inbox
  /// messages ([RealtimeEvent.inboxMessage]).
  Stream<RealtimeEvent> mine();

  /// Whether the connection is open now, for a "Live" chip. Starts with the current value.
  Stream<RealtimeStatus> get status;

  /// The session ended: drop the connection and what it knew about the person (their channel), so whoever signs in
  /// next starts afresh.
  Future<void> forget();

  /// The app went to the background: close the connection (no socket held open in someone's pocket). [resume]
  /// opens it again for the screens still listening.
  void pause();

  void resume();
}

enum RealtimeStatus {
  /// The platform has live updates turned off, or nothing is listening.
  off,
  connecting,
  connected,
}

/// One event from a channel. [data] is the event's JSON payload.
final class RealtimeEvent {
  const new(this.channel, this.name, this.data);

  /// The name Laravel gives a new inbox message sent by broadcast.
  static const inboxMessage = r'Illuminate\Notifications\Events\BroadcastNotificationCreated';

  final String channel;
  final String name;
  final Map<String, Object?> data;

  /// `data[key]` as a string, or null.
  String? string(String key) => switch (data[key]) {
    final String value => value,
    _ => null,
  };

  @override
  String toString() => 'RealtimeEvent($channel, $name, $data)';
}

/// No live updates: the demo, and a platform with them turned off. Screens work as before.
final class NoRealtime implements Realtime {
  const new();

  @override
  Stream<RealtimeEvent> group(String groupId) => const Stream.empty();

  @override
  Stream<RealtimeEvent> mine() => const Stream.empty();

  @override
  Stream<RealtimeStatus> get status => Stream.value(RealtimeStatus.off);

  @override
  Future<void> forget() async {}

  @override
  void pause() {}

  @override
  void resume() {}
}
