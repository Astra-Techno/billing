import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/offline.dart';
import '../core/strings.dart';
import '../main.dart';
import '../theme.dart';
import 'office/products_screen.dart';
import 'office/settings.dart';
import 'printer_screen.dart';

/// A short list on Home for owners and admins: the few things a new shop
/// sets up before the first sale. It goes away once all are done, or when
/// it is hidden.
class SetupChecklist extends StatefulWidget {
  const SetupChecklist({super.key});

  @override
  State<SetupChecklist> createState() => _SetupChecklistState();
}

class _Step {
  const _Step(this.key, this.title, this.hint, this.done, this.open);

  final String key;
  final String title;
  final String hint;
  final bool done;
  final Widget Function() open;
}

class _SetupChecklistState extends State<SetupChecklist> {
  List<_Step>? _steps;
  bool _hidden = true;
  late String _scope;

  String get _key =>
      'setup_hidden_${_scope.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}';

  @override
  void initState() {
    super.initState();
    _scope = scopeOf(SessionScope.read(context).api);
    _load();
  }

  Future<void> _load() async {
    if (!isManager(context)) return;
    final session = SessionScope.read(context);
    final api = session.api;
    try {
      if (await session.store.read(_key) == true) return;
    } catch (_) {}
    Map<String, dynamic> shop;
    try {
      shop = await api.item('Business:counter');
    } on ApiException catch (e) {
      if (e.status != 404) return;
      try {
        shop = await api.item('Business');
      } catch (_) {
        return;
      }
    } catch (_) {
      return;
    }
    // When the count can't be read, don't nag about items.
    var hasItems = true;
    try {
      final res = await api.list('Product', {'limit': 1});
      hasItems = res.total > 0 || res.rows.isNotEmpty;
    } catch (_) {}
    String text(String k) => '${shop[k] ?? ''}'.trim();
    final steps = [
      _Step(
        'profile',
        t('Add shop address and phone'),
        t('Shown at the top of every bill'),
        text('address_line1').isNotEmpty ||
            text('mobile').isNotEmpty ||
            text('phone').isNotEmpty,
        () => const ShopDetailsScreen(ShopPart.profile),
      ),
      _Step(
        'items',
        t('Add your items and prices'),
        t('So the counter can find them'),
        hasItems,
        () => const ProductsScreen(),
      ),
      _Step(
        'upi',
        t('Add your UPI ID'),
        t('Customers scan a QR to pay'),
        text('upi_id').isNotEmpty,
        () => const ShopDetailsScreen(ShopPart.payment),
      ),
      _Step(
        'printer',
        t('Connect a bill printer'),
        t('Optional: print a slip for each sale'),
        session.printer.printer != null,
        () => const PrinterScreen(),
      ),
    ];
    if (!mounted) return;
    setState(() {
      _steps = steps;
      _hidden = steps.every((s) => s.done);
    });
  }

  Future<void> _open(_Step step) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => step.open()));
    if (mounted) _load();
  }

  Future<void> _hide() async {
    setState(() => _hidden = true);
    try {
      await SessionScope.read(context).store.write(_key, true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    if (_hidden || steps == null) return const SizedBox.shrink();
    final done = steps.where((s) => s.done).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        key: const Key('setup-checklist'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('Get your shop ready'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          t('{done} of {all} done', {
                            'done': done,
                            'all': steps.length,
                          }),
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: t('Hide this list'),
                    onPressed: _hide,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 12, 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: done / steps.length,
                    minHeight: 6,
                    backgroundColor: AppColors.line,
                  ),
                ),
              ),
              for (final s in steps)
                ListTile(
                  key: Key('setup-${s.key}'),
                  contentPadding: const EdgeInsets.only(right: 8),
                  onTap: s.done ? null : () => _open(s),
                  leading: Icon(
                    s.done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: s.done ? AppColors.success : AppColors.muted,
                  ),
                  title: Text(
                    s.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: s.done ? AppColors.muted : AppColors.ink,
                      decoration: s.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: s.done ? null : Text(s.hint),
                  trailing: s.done
                      ? null
                      : const Icon(Icons.chevron_right_rounded),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
