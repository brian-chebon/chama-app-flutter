/// The phone's local time and date, from DI, so screens that ask for "the last 90 days" can be tested on a fixed day.
/// (chama_sync's `Clock` is a different thing: UTC timestamps for the outbox.)
///
/// Tests fix it to the demo history's last day, so the dates the app asks for and the data the fakes hold are always
/// the same days, whenever the tests run.
final class LocalClock {
  /// The real time, or always the same time when one is given.
  const new([this._fixed]);

  final DateTime? _fixed;

  DateTime now() => _fixed ?? DateTime.now();

  /// Today's date, with no time of day.
  DateTime today() {
    final now = this.now();
    return DateTime(now.year, now.month, now.day);
  }
}
