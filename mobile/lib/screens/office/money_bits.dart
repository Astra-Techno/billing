import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../../theme.dart';
import '../payment_sheet.dart';

/// Month names, translated.
String monthName(int month) => switch (month) {
  1 => t('January'),
  2 => t('February'),
  3 => t('March'),
  4 => t('April'),
  5 => t('May'),
  6 => t('June'),
  7 => t('July'),
  8 => t('August'),
  9 => t('September'),
  10 => t('October'),
  11 => t('November'),
  _ => t('December'),
};

String monthLabel(DateTime month) => '${monthName(month.month)} ${month.year}';

/// The first and last day of [month], as yyyy-mm-dd.
(String, String) monthRange(DateTime month) {
  final last = DateTime(month.year, month.month + 1, 0).day;
  final m = month.month.toString().padLeft(2, '0');
  return (
    '${month.year}-$m-01',
    '${month.year}-$m-${last.toString().padLeft(2, '0')}',
  );
}

/// The financial year a date falls in, e.g. 2026-27 for December 2026.
String financialYear(DateTime d) {
  final start = d.month >= 4 ? d.year : d.year - 1;
  return '$start-${(start + 1).toString().substring(2)}';
}

/// A month with arrows either side, for pages that show one month at a time.
class MonthBar extends StatelessWidget {
  const MonthBar({super.key, required this.month, required this.onChanged});

  final DateTime month;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final atNow = month.year == now.year && month.month == now.month;
    return Row(
      children: [
        IconButton(
          key: const Key('month-prev'),
          tooltip: t('Previous month'),
          onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Text(
            monthLabel(month),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          key: const Key('month-next'),
          tooltip: t('Next month'),
          onPressed: atNow
              ? null
              : () => onChanged(DateTime(month.year, month.month + 1)),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

/// Cash, UPI, card, bank or cheque, as chips.
class MethodPicker extends StatelessWidget {
  const MethodPicker({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (key, label, icon) in paymentMethods)
        ChoiceChip(
          key: Key('method-$key'),
          avatar: Icon(
            icon,
            size: 18,
            color: value == key ? AppColors.primary : AppColors.muted,
          ),
          label: Text(t(label)),
          selected: value == key,
          showCheckmark: false,
          onSelected: (_) => onChanged(key),
        ),
    ],
  );
}

/// The words for a payment method key.
String methodWords(Object? key) {
  for (final (k, label, _) in paymentMethods) {
    if (k == key) return t(label);
  }
  return '${key ?? ''}';
}

/// A big figure with a caption, for the top of a money page.
class Figure extends StatelessWidget {
  const Figure(this.label, this.value, {super.key, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: AppColors.muted)),
      const SizedBox(height: 2),
      Text(
        value,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    ],
  );
}
