/// Small scheduler driven by a scene's own clock (no timers, so widget tests stay
/// deterministic): queue callbacks at scene times and run them from `tick`.
class Timeline {
  final List<(double, void Function())> _events = [];

  /// Scene time, advanced by [tick].
  double now = 0;

  /// Runs [action] [delay] seconds from now.
  void after(double delay, void Function() action) =>
      _events.add((now + delay, action));

  /// Drops everything still pending (e.g. a new touch replaces what was about to be said).
  void clear() => _events.clear();

  bool get isEmpty => _events.isEmpty;

  void tick(double dt) {
    now += dt;
    final due = _events.where((e) => e.$1 <= now).toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    _events.removeWhere(due.contains);
    for (final (_, action) in due) {
      action();
    }
  }
}
