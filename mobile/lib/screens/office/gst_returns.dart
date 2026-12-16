import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/gstr1.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import 'money_bits.dart';

/// A filing period: one month, or one quarter of a financial year.
class GstPeriod {
  const GstPeriod.month(this.year, this.month) : quarter = null;
  const GstPeriod.quarter(int fyStart, int q)
    : quarter = q,
      year = fyStart,
      month = 0;

  /// For a month, its calendar year; for a quarter, the year the
  /// financial year starts in.
  final int year;
  final int month;
  final int? quarter;

  static const _quarterMonths = [
    [4, 5, 6],
    [7, 8, 9],
    [10, 11, 12],
    [1, 2, 3],
  ];

  /// The calendar months it covers, as (year, month).
  List<(int, int)> get months => quarter == null
      ? [(year, month)]
      : [
          for (final m in _quarterMonths[quarter! - 1])
            (m >= 4 ? year : year + 1, m),
        ];

  String get from {
    final (y, m) = months.first;
    return monthRange(DateTime(y, m)).$1;
  }

  String get to {
    final (y, m) = months.last;
    return monthRange(DateTime(y, m)).$2;
  }

  /// The portal's period code: the last month and its year.
  String get code {
    final (y, m) = months.last;
    return filingPeriod(m, y);
  }

  String get label {
    if (quarter == null) return monthLabel(DateTime(year, month));
    final (y1, m1) = months.first;
    final (y2, m2) = months.last;
    return t('{from} to {to}', {
      'from': '${monthName(m1)} $y1',
      'to': '${monthName(m2)} $y2',
    });
  }

  String get fileName => quarter == null
      ? 'GSTR1_${year}_${month.toString().padLeft(2, '0')}'
      : 'GSTR1_Q${quarter}_$year';
}

/// Makes the GSTR-1 file for a month or quarter from the shop's bills, as
/// the web GST Returns page does. The file is shared for the user to upload
/// on the GST portal themselves.
class GstReturnsScreen extends StatefulWidget {
  const GstReturnsScreen({super.key, this.now});

  /// For tests; today when null.
  final DateTime? now;

  @override
  State<GstReturnsScreen> createState() => _GstReturnsState();
}

class _GstReturnsState extends State<GstReturnsScreen> {
  late final DateTime _now = widget.now ?? DateTime.now();
  late int _fy = _now.month >= 4 ? _now.year : _now.year - 1;
  bool _quarterly = false;
  late GstPeriod _period = GstPeriod.month(_now.year, _now.month);

  Map<String, String> _stateCodes = {};
  List<(String, String, bool)> _gstins = []; // (gstin, label, isShop)
  String? _gstin;
  bool _loading = true;
  String? _error;

  bool _fetching = false;
  List<Map<String, dynamic>>? _bills;
  Map<Object?, List<Map<String, dynamic>>> _items = {};
  final Set<Object?> _picked = {};
  String? _made;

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
      final states = await api.all('IndianState');
      final business = await api.item('Business');
      List locations = const [];
      try {
        locations =
            (await api.task('Inventory', 'overview', {}))['locations']
                as List? ??
            const [];
      } on ApiException catch (_) {
        // Shops with their own GSTIN are optional.
      }
      _stateCodes = {
        for (final s in states)
          '${s['name'] ?? ''}': '${s['code'] ?? ''}'.padLeft(2, '0'),
      };
      final options = <(String, String, bool)>[];
      final own = '${business['gstin'] ?? ''}'.trim();
      if (own.isNotEmpty) {
        options.add((own, '${business['name'] ?? t('Business')}', false));
      }
      for (final l in locations) {
        if (l is! Map) continue;
        final g = '${l['gstin'] ?? ''}'.trim();
        if (g.isEmpty || '${l['active'] ?? 1}' == '0') continue;
        if (options.any((o) => o.$1 == g)) continue;
        options.add((g, '${l['name'] ?? ''}', true));
      }
      _gstins = options;
      _gstin = options.isEmpty ? null : options.first.$1;
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  void _setPeriod(GstPeriod p) => setState(() {
    _period = p;
    _bills = null;
    _made = null;
  });

  Future<void> _find() async {
    final api = SessionScope.read(context).api;
    setState(() {
      _fetching = true;
      _error = null;
      _bills = null;
      _made = null;
    });
    try {
      final shop = _gstins.where((o) => o.$1 == _gstin && o.$3).isNotEmpty;
      final base = <String, dynamic>{
        'filter.from_date': _period.from,
        'filter.to_date': _period.to,
        'limit': 1000,
        if (shop) 'filter.location_gstin': _gstin,
      };
      final lists = await Future.wait([
        for (final s in ['paid', 'partial', 'sent', 'overdue'])
          api.list('Invoice', {...base, 'filter.status': s}),
      ]);
      final otherShops = {
        for (final o in _gstins)
          if (o.$3 && o.$1 != _gstin) o.$1,
      };
      final bills = [
        for (final l in lists)
          for (final b in l.rows)
            if (b['invoice_type'] != 'bill_of_supply' &&
                // Filing for the business leaves out shops with their own.
                (shop || !otherShops.contains(b['location_gstin'])))
              b,
      ]..sort((a, b) => '${a['issue_date']}'.compareTo('${b['issue_date']}'));
      final lines = await Future.wait([
        for (final b in bills)
          api.list('Invoice:items', {'invoice_id': b['id']}),
      ]);
      if (!mounted) return;
      setState(() {
        _bills = bills;
        _items = {
          for (var i = 0; i < bills.length; i++) bills[i]['id']: lines[i].rows,
        };
        _picked
          ..clear()
          ..addAll(bills.map((b) => b['id']));
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  List<Map<String, dynamic>> get _chosen => [
    for (final b in _bills ?? const <Map<String, dynamic>>[])
      if (_picked.contains(b['id'])) b,
  ];

  Future<void> _make() async {
    final gstin = _gstin;
    if (gstin == null) return;
    final json = buildGstr1(
      gstin: gstin,
      period: _period.code,
      bills: _chosen,
      items: _items,
      stateCodes: _stateCodes,
    );
    final text = const JsonEncoder.withIndent('  ').convert(json);
    final name = '${_period.fileName}.json';
    setState(() => _made = name);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(text),
              mimeType: 'application/json',
              name: name,
            ),
          ],
          fileNameOverrides: [name],
          text: 'GSTR-1 file for ${_period.label}',
        ),
      );
    } catch (_) {
      if (mounted) {
        showMessage(context, t('Could not open sharing.'), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('GST returns'))),
      bottomNavigationBar: _bills == null || _bills!.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  key: const Key('gst-make'),
                  onPressed: _picked.isEmpty ? null : _make,
                  icon: const Icon(Icons.ios_share_rounded),
                  label: Text(
                    t('Make and share the file ({n} bills)', {
                      'n': _picked.length,
                    }),
                  ),
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _gstins.isEmpty
          ? ListView(
              children: [
                if (_error != null)
                  ErrorRetry(_error!, onRetry: _load)
                else
                  EmptyNote(
                    t(
                      'Add your GSTIN in the shop settings to make GST '
                      'return files.',
                    ),
                  ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Text(
                  t(
                    'Makes the GSTR-1 file from your bills. You upload it on '
                    'the GST portal yourself.',
                  ),
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                FormSection(
                  title: t('Period'),
                  children: [
                    if (_gstins.length > 1)
                      ChoiceInput<String>(
                        t('File for'),
                        _gstin,
                        [
                          for (final (g, label, _) in _gstins)
                            (g, '$label · $g'),
                        ],
                        onChanged: (v) => setState(() {
                          _gstin = v ?? _gstin;
                          _bills = null;
                          _made = null;
                        }),
                      )
                    else
                      InfoRow(t('GSTIN'), _gstin ?? ''),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          key: const Key('gst-monthly'),
                          label: Text(t('Monthly')),
                          selected: !_quarterly,
                          showCheckmark: false,
                          onSelected: (_) {
                            setState(() => _quarterly = false);
                            _setPeriod(GstPeriod.month(_now.year, _now.month));
                          },
                        ),
                        ChoiceChip(
                          key: const Key('gst-quarterly'),
                          label: Text(t('Quarterly')),
                          selected: _quarterly,
                          showCheckmark: false,
                          onSelected: (_) {
                            setState(() => _quarterly = true);
                            _setPeriod(GstPeriod.quarter(_fy, 1));
                          },
                        ),
                      ],
                    ),
                    ChoiceInput<int>(
                      t('Financial year'),
                      _fy,
                      [
                        for (var y = _thisFy; y >= _thisFy - 3; y--)
                          (y, '$y-${(y + 1).toString().substring(2)}'),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _fy = v);
                        _setPeriod(
                          _quarterly
                              ? GstPeriod.quarter(v, 1)
                              : GstPeriod.month(v, 4),
                        );
                      },
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _quarterly
                          ? [
                              for (var q = 1; q <= 4; q++)
                                _periodChip(
                                  'gst-q$q',
                                  GstPeriod.quarter(_fy, q),
                                ),
                            ]
                          : [
                              for (final m in [
                                4,
                                5,
                                6,
                                7,
                                8,
                                9,
                                10,
                                11,
                                12,
                                1,
                                2,
                                3,
                              ])
                                _periodChip(
                                  'gst-m$m',
                                  GstPeriod.month(m >= 4 ? _fy : _fy + 1, m),
                                  short: true,
                                ),
                            ],
                    ),
                    FilledButton.tonal(
                      key: const Key('gst-find'),
                      onPressed: _fetching ? null : _find,
                      child: Text(
                        _fetching
                            ? t('Finding bills…')
                            : t('Find bills for {period}', {
                                'period': _period.label,
                              }),
                      ),
                    ),
                  ],
                ),
                FormError(_error),
                if (_bills != null) ..._review(),
              ],
            ),
    );
  }

  int get _thisFy => _now.month >= 4 ? _now.year : _now.year - 1;

  bool _future(GstPeriod p) {
    final (y, m) = p.months.first;
    return DateTime(y, m).isAfter(DateTime(_now.year, _now.month));
  }

  Widget _periodChip(String key, GstPeriod p, {bool short = false}) {
    final selected =
        _period.year == p.year &&
        _period.month == p.month &&
        _period.quarter == p.quarter;
    return ChoiceChip(
      key: Key(key),
      label: Text(short ? monthName(p.month) : t('Q{q}', {'q': p.quarter})),
      selected: selected,
      showCheckmark: false,
      onSelected: _future(p) ? null : (_) => _setPeriod(p),
    );
  }

  List<Widget> _review() {
    final bills = _bills!;
    if (bills.isEmpty) {
      return [
        EmptyNote(
          t(
            'No bills found for {period}. Drafts and cancelled bills are '
            'left out.',
            {'period': _period.label},
          ),
        ),
      ];
    }
    final totals = gstTotals(_chosen, _items);
    return [
      if (_made != null)
        Card(
          color: AppColors.successSoft,
          child: ListTile(
            key: const Key('gst-made'),
            leading: const Icon(
              Icons.check_circle_rounded,
              color: AppColors.success,
            ),
            title: Text(t('{file} is ready', {'file': _made})),
            subtitle: Text(
              t(
                'Upload it in the GST portal under Returns, GSTR-1, '
                'Prepare offline.',
              ),
            ),
          ),
        ),
      FormSection(
        title: t('What goes in the file'),
        children: [
          InfoRow(t('Bills to businesses (B2B)'), '${totals.business}'),
          InfoRow(t('Bills to customers (B2C)'), '${totals.retail}'),
          InfoRow(t('Value before GST'), inr(totals.taxable)),
          InfoRow(t('CGST'), inr(totals.cgst)),
          InfoRow(t('SGST'), inr(totals.sgst)),
          InfoRow(t('IGST'), inr(totals.igst)),
          InfoRow(t('Total GST'), inr(totals.gst), bold: true),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: Text(
              t('{n} of {total} bills picked', {
                'n': _picked.length,
                'total': bills.length,
              }),
              style: const TextStyle(color: AppColors.muted),
            ),
          ),
          TextButton(
            key: const Key('gst-all'),
            onPressed: () => setState(() {
              if (_picked.length == bills.length) {
                _picked.clear();
              } else {
                _picked.addAll(bills.map((b) => b['id']));
              }
              _made = null;
            }),
            child: Text(
              _picked.length == bills.length ? t('Pick none') : t('Pick all'),
            ),
          ),
        ],
      ),
      Card(
        child: Column(
          children: [
            for (final b in bills)
              CheckboxListTile(
                key: Key('gst-bill-${b['id']}'),
                value: _picked.contains(b['id']),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _picked.add(b['id']);
                  } else {
                    _picked.remove(b['id']);
                  }
                  _made = null;
                }),
                title: Text(
                  '${b['number'] ?? ''} · ${b['client_name'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  [
                    shortDate(b['issue_date']),
                    if ('${b['client_gstin'] ?? ''}'.isNotEmpty)
                      '${b['client_gstin']}',
                    inr(b['total']),
                  ].join(' · '),
                  style: const TextStyle(color: AppColors.muted),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}
