import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/events.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../core/strings.dart';

/// Sends saved sales now and tells the shop owner how it went.
Future<void> sendWaitingBills(
  BuildContext context, {
  bool retryFailed = false,
}) async {
  final session = SessionScope.read(context);
  final result = await session.offline.sync(
    session.api,
    retryFailed: retryFailed,
  );
  if (result.sent > 0) notifyBillsChanged();
  if (!context.mounted) return;
  final left = session.offline.bills.length;
  if (result.sent > 0 && left == 0) {
    showMessage(
      context,
      plural(result.sent, '{n} sale sent', '{n} sales sent'),
    );
  } else if (result.failed > 0) {
    showMessage(
      context,
      plural(result.failed, '{n} sale needs a look', '{n} sales need a look'),
      error: true,
    );
  } else if (result.offline) {
    showMessage(context, t('Still no internet. They will send later.'));
  } else if (result.sent > 0) {
    showMessage(
      context,
      t('{sent} sent, {left} still waiting', {
        'sent': result.sent,
        'left': left,
      }),
    );
  }
}

/// Sales made with no internet that the server hasn't received yet.
class WaitingBillsScreen extends StatelessWidget {
  const WaitingBillsScreen({super.key});

  Future<void> _remove(BuildContext context, QueuedBill bill) async {
    final queue = SessionScope.read(context).offline;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Remove this sale?')),
        content: Text(
          t(
            'The {amount} sale to {customer} will not reach your '
            'books. Only remove it if you have entered it another way.',
            {'amount': inr(bill.total), 'customer': bill.customer},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Keep')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              minimumSize: const Size(0, 48),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Remove')),
          ),
        ],
      ),
    );
    if (yes == true) await queue.remove(bill.id);
  }

  @override
  Widget build(BuildContext context) {
    final queue = SessionScope.of(context).offline;
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final bills = queue.bills;
        final anyFailed = bills.any((b) => b.failed);
        return Scaffold(
          appBar: AppBar(title: Text(t('Saved on this phone'))),
          body: bills.isEmpty
              ? EmptyNote(
                  t('Every sale has reached the server.'),
                  icon: Icons.cloud_done_outlined,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Text(
                      '${plural(bills.length, '{n} sale', '{n} sales')} · ${inr(queue.total)}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t(
                        'These send by themselves when the internet is back. '
                        'Each one gets its bill number from the server then.',
                      ),
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Column(
                        children: [
                          for (final b in bills) ...[
                            _QueuedTile(b, onRemove: () => _remove(context, b)),
                            if (b != bills.last)
                              const Divider(height: 1, indent: 16),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
          bottomNavigationBar: bills.isEmpty
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton.icon(
                      onPressed: queue.syncing
                          ? null
                          : () => sendWaitingBills(
                              context,
                              retryFailed: anyFailed,
                            ),
                      icon: queue.syncing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.cloud_upload_outlined),
                      label: Text(
                        anyFailed ? t('Try sending again') : t('Send now'),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _QueuedTile extends StatelessWidget {
  const _QueuedTile(this.bill, {required this.onRemove});

  final QueuedBill bill;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final when = DateFormat('d MMM, h:mm a', dateLocale).format(bill.createdAt);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(bill.customer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bill.customer,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '$when · ${bill.method.toUpperCase()}',
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 4),
                if (bill.failed)
                  Text(
                    t('Not accepted: {reason}', {
                      'reason': bill.error ?? t('the server turned it down'),
                    }),

                    style: const TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Text(
                    t('Waiting for internet'),
                    style: TextStyle(
                      color: AppColors.warn,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                inr(bill.total),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              IconButton(
                tooltip: t('Remove this sale'),
                onPressed: onRemove,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
