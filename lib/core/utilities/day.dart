/// Calendar-day helpers.
///
/// Every "day" in IRONLOG is a UTC midnight [DateTime]. Doing day arithmetic in
/// UTC avoids the off-by-one errors that local time causes when a daylight
/// saving change makes a day 23 or 25 hours long.
library;

DateTime dayOf(DateTime d) => DateTime.utc(d.year, d.month, d.day);

DateTime makeDay(int year, int month, int day) =>
    DateTime.utc(year, month, day);

/// Whole days from [from] to [to]; negative when [to] is earlier.
int daysBetween(DateTime from, DateTime to) =>
    dayOf(to).difference(dayOf(from)).inDays;

DateTime addDays(DateTime day, int count) =>
    DateTime.utc(day.year, day.month, day.day + count);

/// Storage key, e.g. `2026-12-27`. Sorts chronologically as text.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

final _keyPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Parses a [dayKey]; returns null for anything that is not a real date.
DateTime? tryParseDay(String? key) {
  if (key == null) return null;
  final m = _keyPattern.firstMatch(key);
  if (m == null) return null;
  final day = DateTime.utc(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
  // DateTime.utc rolls 2026-02-31 over to March, so check the round trip.
  return dayKey(day) == key ? day : null;
}

DateTime parseDay(String key) {
  final day = tryParseDay(key);
  if (day == null) throw FormatException('Not a valid date', key);
  return day;
}
