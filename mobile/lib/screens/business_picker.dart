import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../core/strings.dart';

class BusinessPicker extends StatefulWidget {
  const BusinessPicker({super.key, this.inSheet = false});

  /// True when opened from More to switch shops.
  final bool inSheet;

  @override
  State<BusinessPicker> createState() => _BusinessPickerState();
}

class _BusinessPickerState extends State<BusinessPicker> {
  int? _busyId;

  Future<void> _pick(int id) async {
    setState(() => _busyId = id);
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).chooseBusiness(id);
      if (widget.inSheet) nav.pop();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Choose your shop')),
        actions: [
          if (!widget.inSheet)
            TextButton(onPressed: session.signOut, child: Text(t('Sign out'))),
        ],
      ),
      body: session.businesses.isEmpty
          ? EmptyNote(
              t(
                'This account has no shop yet. Create one on the web app first.',
              ),
              icon: Icons.storefront_outlined,
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: session.businesses.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final b = session.businesses[i];
                final current = b.id == session.api.businessId;
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Avatar(b.name),
                    title: Text(
                      b.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: b.role == null ? null : Text(b.role!),
                    trailing: _busyId == b.id
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : Icon(
                            current ? Icons.check_circle : Icons.chevron_right,
                            color: current
                                ? AppColors.success
                                : AppColors.muted,
                          ),
                    onTap: _busyId == null ? () => _pick(b.id) : null,
                  ),
                );
              },
            ),
    );
  }
}
