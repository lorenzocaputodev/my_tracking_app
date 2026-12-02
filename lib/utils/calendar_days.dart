// --- Mezzanotti già calcolate ---

final Map<int, DateTime> _midnights = <int, DateTime>{};

DateTime _localMidnight(int year, int month, int day) =>
    _midnights[year * 10000 + month * 100 + day] ??=
        DateTime(year, month, day);

void clearCalendarDayCache() => _midnights.clear();

// --- Giorni di calendario ---

DateTime dateOnly(DateTime value) {
  final local = value.toLocal();
  return _localMidnight(local.year, local.month, local.day);
}

DateTime addDays(DateTime day, int days) {
  final target = DateTime.utc(day.year, day.month, day.day + days);
  return _localMidnight(target.year, target.month, target.day);
}

DateTime addMonths(DateTime day, int months) {
  final target = DateTime.utc(day.year, day.month + months, 1);
  return _localMidnight(target.year, target.month, 1);
}

int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;
