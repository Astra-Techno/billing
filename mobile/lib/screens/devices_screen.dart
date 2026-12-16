import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../core/strings.dart';

/// Phones and browsers signed in to this account, so a lost or old phone can
/// be signed out from here.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  int? _ending;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = await api.post('task/Auth/sessions');
      final data = body['data'];
      if (!mounted) return;
      setState(() {
        _rows = data is List
            ? data.whereType<Map<String, dynamic>>().toList()
            : [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.status == 404
            ? t('Your server needs an update to list signed-in devices.')
            : e.message;
        _loading = false;
      });
    }
  }

  Future<void> _end(Map<String, dynamic> row) async {
    final name = deviceLabel(row['name']);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Sign out {name}?', {'name': name})),
        content: Text(
          t(
            'It will need the email and password to sign in again. '
            'Sales already sent stay on the server.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Sign out')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final api = SessionScope.read(context).api;
    final id = int.tryParse('${row['id']}');
    setState(() => _ending = id);
    try {
      await api.post('task/Auth/endSession', {'id': id});
      if (!mounted) return;
      setState(() => _rows.removeWhere((r) => '${r['id']}' == '$id'));
      showMessage(context, t('Signed out of {name}', {'name': name}));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _ending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('Signed-in devices'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: ErrorRetry(_error!, onRetry: _load))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: Text(
                      t(
                        'Phones and browsers signed in with your account. '
                        'Sign out any you no longer use.',
                      ),
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                  Card(
                    child: Column(
                      children: [for (final row in _rows) _tile(row)],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _tile(Map<String, dynamic> row) {
    final current = row['current'] == true;
    final name = deviceLabel(row['name']);
    final id = int.tryParse('${row['id']}');
    return ListTile(
      leading: Icon(
        name == t('Web browser')
            ? Icons.laptop_chromebook_outlined
            : Icons.smartphone_outlined,
        color: AppColors.primary,
      ),
      title: Text(name),
      subtitle: Text(
        current
            ? t('This phone')
            : lastUsed(row['last_used_at'] ?? row['created_at']),
      ),
      trailing: current
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                t('In use'),
                style: TextStyle(
                  color: AppColors.success,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : _ending == id
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : TextButton(
              onPressed: _ending == null ? () => _end(row) : null,
              child: Text(t('Sign out')),
            ),
    );
  }
}

/// "web" is what the server calls a sign-in that sent no device name.
String deviceLabel(dynamic name) {
  final n = '${name ?? ''}'.trim();
  return n.isEmpty || n == 'web' ? t('Web browser') : n;
}

/// "Used today", "Used yesterday" or "Used 3 Dec". The server sends its own
/// local time, so only the day is shown.
String lastUsed(dynamic value, [DateTime? now]) {
  final d = DateTime.tryParse('${value ?? ''}');
  if (d == null) return t('Not used yet');
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return t('Used today');
  if (diff == 1) return t('Used yesterday');
  return d.year == n.year
      ? t('Used {date}', {'date': DateFormat('d MMM', dateLocale).format(d)})
      : t('Used {date}', {
          'date': DateFormat('d MMM yyyy', dateLocale).format(d),
        });
}
