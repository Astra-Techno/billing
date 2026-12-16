import 'package:ai_billing/core/format.dart';
import 'package:ai_billing/screens/office/expenses.dart';
import 'package:ai_billing/screens/office/gst_returns.dart';
import 'package:ai_billing/screens/office/reports.dart';
import 'package:ai_billing/screens/office/staff.dart';
import 'package:ai_billing/screens/office/timesheets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'office_rig.dart';
import 'purchases_test.dart' show opener;

void main() {
  testWidgets('expenses show the month and its total', (tester) async {
    final server = OfficeServer()
      ..on(
        'list/Expense',
        (_) => [
          {
            'id': 1,
            'description': 'Shop rent',
            'category_name': 'Rent',
            'expense_date': '2026-12-05',
            'method': 'neft',
            'total_amount': 15000,
            'gst_amount': 0,
          },
          {
            'id': 2,
            'description': 'Electricity',
            'expense_date': '2026-12-09',
            'method': 'upi',
            'total_amount': 2360,
            'gst_amount': 360,
          },
        ],
      );
    await pumpOffice(tester, const ExpensesScreen(), server: server);
    expect(find.text('Shop rent'), findsOneWidget);
    expect(find.text('₹17,360'), findsOneWidget);
    expect(find.text('₹360'), findsOneWidget);
    final call = server.calls.last;
    final (from, to) = (
      call.query['filter.from_date']!,
      call.query['filter.to_date']!,
    );
    expect(from.endsWith('-01'), isTrue);
    expect(to.substring(0, 7), from.substring(0, 7));

    await tester.tap(find.byKey(const Key('month-prev')));
    await tester.pumpAndSettle();
    expect(
      server.calls.last.query['filter.from_date']!.compareTo(from) < 0,
      isTrue,
    );
  });

  testWidgets('add an expense with a new category', (tester) async {
    var categories = [
      {'id': 3, 'name': 'Rent'},
    ];
    final server = OfficeServer()
      ..on('all/ExpenseCategory', (_) => categories)
      ..on('task/Expense/addCategory', (c) {
        categories = [
          ...categories,
          {'id': 4, 'name': c.body['name']},
        ];
        return {'category_id': 4};
      })
      ..on('task/Expense/create', (_) => {'expense_id': 10});
    await pumpOffice(tester, opener(const ExpenseFormScreen()), server: server);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('expense-desc')), 'Tea');
    await tester.enterText(find.byKey(const Key('expense-total')), '200');
    await tester.enterText(find.byKey(const Key('expense-gst')), '200');
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(
      find.text('The GST must be less than the amount spent.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('expense-gst')), '');

    await tester.ensureVisible(find.byKey(const Key('category-add')));
    await tester.tap(find.byKey(const Key('category-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('category-name')), 'Staff tea');
    await tester.tap(find.byKey(const Key('category-save')));
    await tester.pumpAndSettle();
    expect(
      server.posts('task/Expense/addCategory').single.body['name'],
      'Staff tea',
    );
    expect(find.text('Staff tea'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('method-upi')));
    await tester.tap(find.byKey(const Key('method-upi')));
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/Expense/create').single.body;
    expect(body['description'], 'Tea');
    expect(body['total_amount'], 200);
    expect(body['gst_amount'], 0);
    expect(body['category_id'], 4);
    expect(body['method'], 'upi');
    expect(body['expense_date'], today());
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('add a person to the staff list', (tester) async {
    final server = OfficeServer()
      ..on('task/StaffMember/create', (_) => {'staff_id': 2});
    await pumpOffice(tester, opener(const StaffFormScreen()), server: server);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter the person\'s name.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('staff-name')), 'Selvi');
    await tester.enterText(find.byKey(const Key('staff-role')), 'Cashier');
    await tester.enterText(find.byKey(const Key('staff-salary')), '12000');
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/StaffMember/create').single.body;
    expect(body['name'], 'Selvi');
    expect(body['role'], 'Cashier');
    expect(body['monthly_salary'], 12000);
  });

  testWidgets('work out a month of salaries, change one and pay it', (
    tester,
  ) async {
    var runs = <Map<String, dynamic>>[];
    final server = OfficeServer()
      ..on('list/Payroll', (_) => runs)
      ..on('task/Payroll/generate', (c) {
        runs = [
          {
            'id': 7,
            'staff_name': 'Selvi',
            'basic_salary': 12000,
            'working_days': c.body['working_days'],
            'days_worked': c.body['working_days'],
            'bonus': 0,
            'deductions': 0,
            'net_pay': 12000,
            'status': 'draft',
          },
        ];
        return {'count': 1};
      })
      ..on('task/Payroll/update', (_) => {'id': 7})
      ..on('task/Payroll/pay', (_) {
        runs = [
          {...runs.single, 'status': 'paid', 'net_pay': 10000},
        ];
        return {'id': 7};
      });
    await pumpOffice(tester, const PayrollScreen(), server: server);
    expect(find.byKey(const Key('payroll-pay-all')), findsNothing);
    await tester.enterText(find.byKey(const Key('payroll-days')), '24');
    await tester.tap(find.byKey(const Key('payroll-generate')));
    await tester.pumpAndSettle();
    final gen = server.posts('task/Payroll/generate').single.body;
    expect(gen['working_days'], 24);
    expect(gen['month'], DateTime.now().month);
    expect(find.text('Selvi'), findsOneWidget);
    expect(find.text('Not paid'), findsOneWidget);
    expect(find.byKey(const Key('payroll-pay-all')), findsOneWidget);

    await tester.tap(find.byKey(const Key('run-7')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('run-days')), '20');
    await tester.pumpAndSettle();
    expect(find.text('₹10,000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('run-pay')));
    await tester.pumpAndSettle();
    final upd = server.posts('task/Payroll/update').single.body;
    expect(upd['days_worked'], 20);
    expect(
      find.text('₹10,000 is added to expenses under Salary.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('method-upi')));
    await tester.tap(find.byKey(const Key('paid-save')));
    await tester.pumpAndSettle();
    final pay = server.posts('task/Payroll/pay').single.body;
    expect(pay['id'], 7);
    expect(pay['method'], 'upi');
    expect(pay['paid_date'], today());
    expect(find.text('Paid'), findsWidgets);
    expect(find.byKey(const Key('payroll-pay-all')), findsNothing);
  });

  testWidgets('an owner approves waiting hours', (tester) async {
    var status = 'pending';
    final server = OfficeServer()
      ..on(
        'list/Timesheet',
        (_) => [
          {
            'id': 4,
            'user_name': 'Selvi',
            'work_date': '2026-12-15',
            'hours': 6.5,
            'description': 'Stock count',
            'status': status,
          },
        ],
      )
      ..on('task/Timesheet/approve', (_) {
        status = 'approved';
        return null;
      });
    await pumpOffice(
      tester,
      const TimesheetsScreen(),
      server: server,
      role: 'owner',
    );
    expect(find.text('Stock count'), findsOneWidget);
    expect(find.text('6.5 h'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ts-approve-4')));
    await tester.pumpAndSettle();
    expect(server.posts('task/Timesheet/approve').single.body, {'id': 4});
    expect(find.byKey(const Key('ts-approve-4')), findsNothing);
  });

  testWidgets('staff see and log only their own hours', (tester) async {
    final server = OfficeServer()
      ..on('list/Timesheet:my', (_) => [])
      ..on('task/Timesheet/create', (_) => {'id': 9});
    await pumpOffice(
      tester,
      const TimesheetsScreen(),
      server: server,
      role: 'staff',
    );
    expect(server.calls.any((c) => c.path == 'list/Timesheet'), isFalse);
    await tester.tap(find.byKey(const Key('ts-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ts-hours')), '4');
    await tester.enterText(find.byKey(const Key('ts-desc')), 'Billing');
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/Timesheet/create').single.body;
    expect(body['hours'], 4);
    expect(body['work_date'], today());
  });

  testWidgets('reports add up sales, expenses and unpaid bills', (
    tester,
  ) async {
    final server = OfficeServer()
      ..on(
        'list/Report:profitLoss',
        (_) => [
          {
            'month': '2026-11',
            'revenue': 9000,
            'gst_collected': 450,
            'collected': 9450,
          },
          {
            'month': '2026-12',
            'revenue': 20000,
            'gst_collected': 1000,
            'collected': 15000,
          },
        ],
      )
      ..on(
        'list/Expense',
        (_) => [
          {'total_amount': 5900, 'gst_amount': 900, 'category_name': 'Rent'},
        ],
      )
      ..on(
        'list/Report:paymentCollection',
        (_) => [
          {'amount': 10000, 'method': 'cash'},
          {'amount': 5000, 'method': 'upi'},
        ],
      )
      ..on(
        'list/Report:ageing',
        (_) => [
          {'amount_due': 3000, 'ageing_bucket': '31-60_days'},
        ],
      );
    await pumpOffice(
      tester,
      ReportsScreen(now: DateTime(2026, 12, 16)),
      server: server,
    );
    final pl = server.calls.firstWhere(
      (c) => c.path == 'list/Report:profitLoss',
    );
    expect(pl.query['financial_year'], '2026-27');
    // December sales 20,000 less expenses before GST 5,000.
    expect(find.text('₹15,000'), findsWidgets);
    expect(find.text('Sales less expenses'), findsOneWidget);
    expect(find.text('₹20,000'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Late 31 to 60 days'), 200);
    expect(find.text('1 bills still to be paid'), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('report-year')), -200);
    await tester.tap(find.byKey(const Key('report-year')));
    await tester.pumpAndSettle();
    expect(find.text('₹29,000'), findsOneWidget);
  });

  testWidgets('GST returns find the month\'s bills and pick them', (
    tester,
  ) async {
    final server = OfficeServer()
      ..on(
        'item/Business',
        (_) => {'name': 'Lakshmi Stores', 'gstin': '33AAAAA0000A1Z5'},
      )
      ..on('task/Inventory/overview', (_) => {'locations': []})
      ..on(
        'list/Invoice',
        (c) => c.query['filter.status'] == 'paid'
            ? [
                {
                  'id': 41,
                  'number': 'INV-0041',
                  'invoice_type': 'tax_invoice',
                  'issue_date': '2026-11-03',
                  'client_name': 'Ravi',
                  'total': 840,
                },
                {
                  'id': 42,
                  'number': 'BOS-0001',
                  'invoice_type': 'bill_of_supply',
                  'issue_date': '2026-11-04',
                  'total': 100,
                },
              ]
            : [],
      )
      ..on(
        'list/Invoice:items',
        (_) => [
          {
            'taxable_amt': 800,
            'cgst_amt': 20,
            'sgst_amt': 20,
            'igst_amt': 0,
            'total': 840,
            'gst_rate': 5,
          },
        ],
      );
    await pumpOffice(
      tester,
      GstReturnsScreen(now: DateTime(2026, 12, 16)),
      server: server,
    );
    expect(find.text('33AAAAA0000A1Z5'), findsOneWidget);
    await tester.tap(find.byKey(const Key('gst-m11')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('gst-find')));
    await tester.pumpAndSettle();
    final call = server.calls.firstWhere((c) => c.path == 'list/Invoice');
    expect(call.query['filter.from_date'], '2026-11-01');
    expect(call.query['filter.to_date'], '2026-11-30');
    await tester.scrollUntilVisible(find.text('Total GST'), 200);
    expect(find.text('₹40'), findsOneWidget);
    expect(find.text('₹800'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('gst-bill-41')), 200);
    expect(find.byKey(const Key('gst-bill-42')), findsNothing);
    expect(find.text('BOS-0001'), findsNothing);
    expect(find.text('Make and share the file (1 bills)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('gst-bill-41')));
    await tester.pumpAndSettle();
    expect(find.text('Make and share the file (0 bills)'), findsOneWidget);
  });
}
