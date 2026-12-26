import 'package:intl/intl.dart';

/// Shared number and date formatting.
abstract final class Fmt {
  static final _grouped = NumberFormat('#,##0');
  static final _short = DateFormat('d MMM');
  static final _long = DateFormat('EEEE d MMMM');
  static final _full = DateFormat('d MMM yyyy');
  static final _weekday = DateFormat('EEE');
  static final _month = DateFormat('MMMM yyyy');

  /// `62`, `62.4`: up to one decimal, or two when the value needs it.
  static String kg(double v) {
    final s = v.toStringAsFixed(2);
    return s.endsWith('00')
        ? s.substring(0, s.length - 3)
        : s.endsWith('0')
        ? s.substring(0, s.length - 1)
        : s;
  }

  static String kg1(double v) => _noNegativeZero(v.toStringAsFixed(1));

  static String signedKg(double v) {
    final s = kg1(v);
    return s.startsWith('-') ? '−${s.substring(1)}' : (s == '0.0' ? s : '+$s');
  }

  static String _noNegativeZero(String s) => s == '-0.0' ? '0.0' : s;

  static String whole(num v) => _grouped.format(v.round());
  static String percent(double fraction) => '${(fraction * 100).round()}%';
  static String litres(int ml) => '${kg(ml / 1000)} L';

  static String shortDate(DateTime d) => _short.format(d);
  static String longDate(DateTime d) => _long.format(d);
  static String fullDate(DateTime d) => _full.format(d);
  static String weekday(DateTime d) => _weekday.format(d);
  static String month(DateTime d) => _month.format(d);

  static String days(int n) => n == 1 ? '1 day' : '${whole(n)} days';

  static String relativeDay(DateTime day, DateTime today) =>
      switch (day.difference(today).inDays) {
        0 => 'Today',
        -1 => 'Yesterday',
        1 => 'Tomorrow',
        _ => shortDate(day),
      };

  static String time(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// Accepts "62.4" and "62,4".
double? parseDecimal(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));
