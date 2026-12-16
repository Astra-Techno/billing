import 'package:intl/intl.dart';

import 'strings.dart';

final _inr = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
final _inrWhole = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

double toNum(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// ₹1,23,456 for whole rupees, ₹1,23,456.50 when there are paise.
String inr(dynamic value) {
  final n = toNum(value);
  return (n - n.truncate()).abs() < 0.005
      ? _inrWhole.format(n)
      : _inr.format(n);
}

String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String today() => ymd(DateTime.now());

/// "16 Dec" this year, "16 Dec 2025" otherwise.
String shortDate(dynamic value) {
  final d = DateTime.tryParse('${value ?? ''}');
  if (d == null) return '';
  return d.year == DateTime.now().year
      ? DateFormat('d MMM', dateLocale).format(d)
      : DateFormat('d MMM yyyy', dateLocale).format(d);
}

String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return t('Good morning');
  if (h < 17) return t('Good afternoon');
  return t('Good evening');
}

String initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

/// "at 4:10 PM" today, "on 15 Dec, 4:10 PM" earlier.
String savedWhen(DateTime when, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final time = DateFormat('h:mm a', dateLocale).format(when);
  final sameDay =
      when.year == n.year && when.month == n.month && when.day == n.day;
  return sameDay
      ? t('at {time}', {'time': time})
      : t('on {date}, {time}', {
          'date': DateFormat('d MMM', dateLocale).format(when),
          'time': time,
        });
}
