import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../theme.dart';
import '../core/strings.dart';

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = switch (status) {
      'paid' => (t('Paid'), AppColors.success, AppColors.successSoft),
      'overdue' => (t('Overdue'), AppColors.danger, AppColors.dangerSoft),
      'partial' => (t('Part paid'), AppColors.warn, AppColors.warnSoft),
      'sent' => (t('Unpaid'), AppColors.primary, AppColors.primarySoft),
      'draft' => (t('Draft'), AppColors.muted, const Color(0xFFF1F2F4)),
      'cancelled' => (t('Cancelled'), AppColors.muted, const Color(0xFFF1F2F4)),
      _ => (status, AppColors.muted, const Color(0xFFF1F2F4)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 44});

  final String name;
  final double size;

  static const _palette = [
    (Color(0xFFEEF1FE), AppColors.primary),
    (Color(0xFFE7F6EE), AppColors.success),
    (Color(0xFFFFF4E5), AppColors.warn),
    (Color(0xFFF3E8FF), Color(0xFF6B21A8)),
    (Color(0xFFE0F2FE), Color(0xFF075985)),
  ];

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _palette[name.hashCode.abs() % _palette.length];
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: bg,
      child: Text(
        initials(name),
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// One bill in a list: avatar, customer, number and date, amount and status.
class BillTile extends StatelessWidget {
  const BillTile(this.bill, {super.key, this.onTap});

  final Map<String, dynamic> bill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = '${bill['client_name'] ?? t('Walk-in Customer')}';
    final number = bill['number']?.toString();
    final status = '${bill['status'] ?? ''}';
    final due = toNum(bill['amount_due']);
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Avatar(name),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${number ?? t('Draft')} · ${shortDate(bill['issue_date'])}',
        style: const TextStyle(color: AppColors.muted),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            inr(bill['total']),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 4),
          if (status == 'partial' && due > 0)
            Text(
              t('{amount} due', {'amount': inr(due)}),
              style: const TextStyle(
                color: AppColors.warn,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            StatusChip(status),
        ],
      ),
    );
  }
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry(this.message, {super.key, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off_rounded, size: 40, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: Text(t('Try again'))),
        ],
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(
    this.text, {
    super.key,
    this.icon = Icons.receipt_long_outlined,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(
      children: [
        Icon(icon, size: 44, color: AppColors.line),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted),
        ),
      ],
    ),
  );
}

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? AppColors.danger : AppColors.ink,
      ),
    );
}

/// A calm note that the phone is working without internet.
class OfflineNote extends StatelessWidget {
  const OfflineNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.warnSoft,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.cloud_off_rounded, color: AppColors.warn, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(color: AppColors.warn)),
        ),
      ],
    ),
  );
}

/// The end of a list read page by page: a spinner while the next page is on
/// its way, otherwise a button that fetches it. Lists also fetch it
/// themselves near the end of a scroll; the button is there for when the
/// first page does not fill the screen or a page failed.
class LoadMoreRow extends StatelessWidget {
  const LoadMoreRow({
    super.key,
    required this.loading,
    required this.shown,
    required this.total,
    required this.onMore,
  });

  final bool loading;
  final int shown;
  final int total;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Center(
      child: loading
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : TextButton(
              key: const Key('load-more'),
              onPressed: onMore,
              child: Text(
                t('Show more ({n} of {total})', {'n': shown, 'total': total}),
              ),
            ),
    ),
  );
}

/// For a [NotificationListener] around a list read page by page: calls
/// [onNearEnd] when the list is scrolled close to its end, so the next page
/// arrives before the user gets there. The call waits for the current frame,
/// because a scroll can report while the screen is being laid out.
bool nearListEnd(ScrollNotification n, VoidCallback onNearEnd) {
  if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 600) {
    Future.microtask(onNearEnd);
  }
  return false;
}
