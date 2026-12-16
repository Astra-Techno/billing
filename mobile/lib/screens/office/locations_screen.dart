import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';

String placeKind(String type) => switch (type) {
  'godown' => t('Godown'),
  'damaged' => t('Damaged stock'),
  _ => t('Shop'),
};

/// The shop's places that hold stock: shops, godowns and a damaged-stock
/// corner, as on the web Inventory page.
class LocationsScreen extends StatefulWidget {
  const LocationsScreen({super.key});

  @override
  State<LocationsScreen> createState() => _LocationsScreenState();
}

class _LocationsScreenState extends State<LocationsScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await SessionScope.read(context).api
          .task('Inventory', 'overview', {});
      if (!mounted) return;
      setState(
        () => _rows = [
          for (final l in (data['locations'] as List? ?? const []))
            if (l is Map<String, dynamic>) l,
        ],
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open([Map<String, dynamic>? place]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LocationFormScreen(place: place)),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: Text(t('Shops and godowns'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-place'),
        onPressed: () => _open(),
        icon: const Icon(Icons.add_business_rounded),
        label: Text(t('Add')),
      ),
      body: rows == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  Card(
                    child: Column(
                      children: [
                        for (final l in rows)
                          ListTile(
                            key: Key('place-${l['id']}'),
                            onTap: () => _open(l),
                            leading: Icon(
                              l['type'] == 'godown'
                                  ? Icons.warehouse_outlined
                                  : Icons.storefront_outlined,
                              color: toNum(l['active']) > 0
                                  ? AppColors.primary
                                  : AppColors.muted,
                            ),
                            title: Text(
                              '${l['name']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              [
                                placeKind('${l['type']}'),
                                if ('${l['city'] ?? ''}'.isNotEmpty)
                                  '${l['city']}',
                                if (toNum(l['active']) == 0) t('Switched off'),
                              ].join(' · '),
                              style: const TextStyle(color: AppColors.muted),
                            ),
                            trailing: toNum(l['is_default']) > 0
                                ? Text(
                                    t('Main'),
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Adds or changes one shop or godown.
class LocationFormScreen extends StatefulWidget {
  const LocationFormScreen({super.key, this.place});

  final Map<String, dynamic>? place;

  @override
  State<LocationFormScreen> createState() => _LocationFormScreenState();
}

class _LocationFormScreenState extends State<LocationFormScreen> {
  late final _p = widget.place ?? const <String, dynamic>{};
  late final _name = TextEditingController(text: '${_p['name'] ?? ''}');
  late String _type = '${_p['type'] ?? 'shop'}';
  late final _address = TextEditingController(text: '${_p['address'] ?? ''}');
  late final _gstin = TextEditingController(text: '${_p['gstin'] ?? ''}');
  late int? _state = int.tryParse('${_p['state_id'] ?? ''}');
  late final _city = TextEditingController(text: '${_p['city'] ?? ''}');
  late final _pincode = TextEditingController(text: '${_p['pincode'] ?? ''}');
  late bool _main = toNum(_p['is_default']) > 0;
  late bool _active = _p.isEmpty || toNum(_p['active']) > 0;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.place != null;

  @override
  void dispose() {
    for (final c in [_name, _address, _gstin, _city, _pincode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = t('Enter the name (at least 2 letters).'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SessionScope.read(context).api.task('Inventory', 'saveLocation', {
        if (_editing) 'id': _p['id'],
        'name': _name.text.trim(),
        'type': _type,
        'address': _address.text.trim(),
        'gstin': _gstin.text.trim().toUpperCase(),
        'state_id': _state,
        'city': _city.text.trim(),
        'pincode': _pincode.text.trim(),
        'is_default': _main,
        'active': _active,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete {name}?', {'name': _name.text.trim()}),
      body: t(
        'Only a place with no stock left can be deleted. The main shop '
        'cannot be deleted.',
      ),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final done = await runTask(context, 'Inventory', 'deleteLocation', {
      'id': _p['id'],
    });
    if (done != null) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_editing ? '${_p['name']}' : t('Add shop or godown')),
      actions: [
        if (_editing && toNum(_p['is_default']) == 0)
          IconButton(
            key: const Key('place-delete'),
            tooltip: t('Delete'),
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
      ],
    ),
    bottomNavigationBar: SaveBar(
      label: t('Save'),
      busy: _saving,
      onPressed: _save,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        FormError(_error),
        FormSection(
          children: [
            TextInput(t('Name'), _name, key: const Key('place-name')),
            ChoiceInput<String>(t('Kind of place'), _type, [
              ('shop', t('Shop')),
              ('godown', t('Godown')),
              ('damaged', t('Damaged stock')),
            ], onChanged: (v) => setState(() => _type = v ?? _type)),
            SwitchInput(
              t('Main place'),
              _main,
              subtitle: t(
                'Sales and new stock use it unless you pick another.',
              ),
              onChanged: (v) => setState(() => _main = v),
            ),
            if (_editing && toNum(_p['is_default']) == 0)
              SwitchInput(
                t('In use'),
                _active,
                onChanged: (v) => setState(() => _active = v),
              ),
          ],
        ),
        FormSection(
          title: t('Address'),
          children: [
            TextInput(t('Address'), _address, maxLines: 2),
            TextInput(t('Town or city'), _city),
            Row(
              children: [
                Expanded(
                  child: StateInput(
                    t('State'),
                    _state,
                    onChanged: (v) => setState(() => _state = v),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 120,
                  child: TextInput(
                    t('PIN code'),
                    _pincode,
                    keyboard: TextInputType.number,
                  ),
                ),
              ],
            ),
            TextInput(
              t('GSTIN (if different)'),
              _gstin,
              capitalization: TextCapitalization.characters,
            ),
          ],
        ),
      ],
    ),
  );
}
