<?php

namespace App\Core;

/**
 * Which read queries (/list, /all, /item, /count, /options, /group-list) a
 * signed-in user may run.
 *
 * Only the names in POLICY can be read over HTTP. Everything else, such as
 * User.*, Admin.* and Business.withPlan, is refused: those queries are for
 * internal use by tasks only.
 *
 * A rule is a list of page permissions (as in useRole.js); the user needs any
 * one of them. Owners and admins always pass. Two special values:
 *   '*'      any member of the current business
 *   '@owner' owner or admin only
 */
class ReadAccess
{
    private const INVOICE_DETAIL = ['invoices', 'credit_notes', 'clients', 'payments', 'reports', 'gst'];

    public const POLICY = [
        // Reference data any member needs to fill a bill
        'Business.entity'         => ['*'],
        'Business.counter'        => ['*'],
        'Client.all'              => ['*'],
        'Client.list'             => ['*'],
        'Client.options'          => ['*'],
        'Client.entity'           => ['*'],
        'Product.all'             => ['*'],
        'Product.changes'         => ['*'],
        'Product.list'            => ['*'],
        'Product.options'         => ['*'],
        'Product.entity'          => ['*'],
        'TaxRate.all'             => ['*'],
        'TaxRate.list'            => ['*'],
        'TaxRate.entity'          => ['*'],
        'IndianState.all'         => ['*'],
        'ExpenseCategory.all'     => ['*'],
        'Expense.categories'      => ['*'],

        // Dashboard (every member sees it, as in the app)
        'Dashboard.stats'                => ['*'],
        'Dashboard.summary'              => ['*'],
        'Dashboard.today'                => ['*'],
        'Dashboard.monthlyRevenue'       => ['*'],
        'Dashboard.topOutstandingClients'=> ['*'],
        'Dashboard.recentInvoices'       => ['*'],
        'Dashboard.recentPayments'       => ['*'],
        'Dashboard.gstSummary'           => ['*'],
        'Dashboard.expenseSummary'       => ['*'],
        'Invoice.list'            => ['dashboard', 'invoices', 'credit_notes', 'clients', 'payments', 'reports', 'gst'],
        'Invoice.overdue'         => ['dashboard', 'invoices', 'clients', 'payments', 'reports'],

        'Invoice.entity'          => self::INVOICE_DETAIL,
        'Invoice.items'           => self::INVOICE_DETAIL,
        'Invoice.payments'        => self::INVOICE_DETAIL,
        'Invoice.recurring'       => ['invoices'],
        'Client.contacts'         => ['clients', 'invoices'],
        'Client.topItems'         => ['clients', 'invoices'],
        'Client.outstanding'      => ['clients', 'invoices', 'reports'],
        'Payment.list'            => ['payments', 'invoices', 'clients'],
        'EwayBill.list'           => ['invoices'],
        'EwayBill.entity'         => ['invoices'],

        'Quote.list'              => ['quotes', 'invoices'],
        'Quote.entity'            => ['quotes', 'invoices'],
        'Quote.items'             => ['quotes', 'invoices'],
        'DeliveryChallan.list'    => ['delivery_challans', 'invoices'],
        'DeliveryChallan.entity'  => ['delivery_challans', 'invoices'],
        'DeliveryChallan.items'   => ['delivery_challans', 'invoices'],
        'CreditNote.list'         => ['credit_notes', 'invoices'],
        'CreditNote.entity'       => ['credit_notes', 'invoices'],
        'CreditNote.items'        => ['credit_notes', 'invoices'],

        'PurchaseOrder.list'      => ['purchase_orders', 'purchases'],
        'PurchaseOrder.entity'    => ['purchase_orders', 'purchases'],
        'PurchaseOrder.items'     => ['purchase_orders', 'purchases'],
        'PurchaseInvoice.list'    => ['purchases'],
        'PurchaseInvoice.entity'  => ['purchases'],
        'PurchaseInvoice.items'   => ['purchases'],
        'PurchaseInvoice.payments'=> ['purchases'],
        'PurchaseReturn.list'     => ['purchases'],
        'PurchaseReturn.entity'   => ['purchases'],
        'PurchaseReturn.items'    => ['purchases'],

        'Expense.list'            => ['expenses', 'reports'],
        'Expense.entity'          => ['expenses'],

        'Report.gstrB2b'          => ['reports', 'gst'],
        'Report.gstrB2c'          => ['reports', 'gst'],
        'Report.hsnSummary'       => ['reports', 'gst'],
        'Report.profitLoss'       => ['reports'],
        'Report.ageing'           => ['reports'],
        'Report.paymentCollection'=> ['reports', 'payments'],

        'Payroll.list'            => ['payroll'],
        'Payroll.summary'         => ['payroll'],
        'StaffMember.list'        => ['payroll'],
        'StaffMember.entity'      => ['payroll'],

        'Timesheet.list'          => ['@owner'],
        'Timesheet.entity'        => ['@owner'],
        'Timesheet.my'            => ['*'],
    ];

    /** Names readable without signing in (see the public /all route). */
    public const PUBLIC = ['IndianState.all'];

    /**
     * @param string        $name        "Class.method"
     * @param string|null   $role        business_role of the user, null when not a member
     * @param array|null    $permissions page permissions; null or [] means "not set"
     */
    public static function allows(string $name, ?string $role, ?array $permissions): bool
    {
        $rule = self::POLICY[$name] ?? null;
        if ($rule === null || $role === null || $role === '') return false;
        if (in_array($role, ['owner', 'admin'], true)) return true;
        if (in_array('*', $rule, true)) return true;
        if (in_array('@owner', $rule, true)) return false;

        // Members with no custom permissions see the dashboard only (useRole.js)
        $perms = $permissions ?: ['dashboard'];
        return (bool) array_intersect($rule, $perms);
    }

    /** Check the signed-in user, or stop the request with 403. */
    public static function check(string $name): void
    {
        $user = Auth::user();
        $role = $user->business_role ?? null;

        $permissions = null;
        if ($role && !in_array($role, ['owner', 'admin'], true) && Auth::businessId()) {
            $row = DB::selectOne(
                'SELECT permissions FROM business_users WHERE business_id = ? AND user_id = ? AND active = 1 LIMIT 1',
                [Auth::businessId(), Auth::id()]
            );
            $permissions = $row && $row->permissions ? json_decode($row->permissions, true) : null;
        }

        if (!self::allows($name, $role, is_array($permissions) ? $permissions : null))
            throw new \Exception('You do not have access to this data.', 403);
    }
}
