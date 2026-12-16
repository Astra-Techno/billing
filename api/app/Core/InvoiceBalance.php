<?php

namespace App\Core;

/**
 * Works out what is still owed on an invoice from everything that touches it,
 * so payments, credit notes and debit notes can never wipe each other out.
 *
 *   settled (amount_paid) = payments + adjusted credit notes
 *   amount_due            = total + issued debit notes - settled   (never below 0)
 *
 * amount_paid keeps its existing meaning (money and credits settled), so no
 * database change is needed.
 */
final class InvoiceBalance
{
    /** Pure calculation, kept separate so it can be unit tested. */
    public static function compute(float $total, float $payments, float $credits, float $debits, string $status): array
    {
        $settled = Money::round2($payments + $credits);
        $due     = Money::round2($total + $debits - $settled);
        if ($due < 0) $due = 0.0;

        if ($status !== 'cancelled') {
            if ($settled > 0) {
                $status = $due <= 0 ? 'paid' : 'partial';
            } elseif (in_array($status, ['paid', 'partial'], true)) {
                $status = $due <= 0 ? 'paid' : 'sent';
            }
            // otherwise draft, sent and overdue stay as they are
        }

        return ['amount_paid' => $settled, 'amount_due' => $due, 'status' => $status];
    }

    /** Recalculate and save. Call inside the same transaction as the change. */
    public static function recalc(int $invoiceId, int $businessId): array
    {
        $invoice = DB::selectOne(
            'SELECT id, total, status, paid_at FROM invoices WHERE id = ? AND business_id = ? FOR UPDATE',
            [$invoiceId, $businessId]
        );
        if (!$invoice) throw new \Exception('Invoice not found.', 404);

        $sum = fn(string $sql) => (float)(DB::selectOne($sql, [$invoiceId, $businessId])->amount ?? 0);
        $payments = $sum('SELECT COALESCE(SUM(amount), 0) AS amount FROM payments WHERE invoice_id = ? AND business_id = ?');
        $credits  = $sum("SELECT COALESCE(SUM(total), 0) AS amount FROM credit_notes WHERE invoice_id = ? AND business_id = ? AND status = 'adjusted'");
        $debits   = $sum("SELECT COALESCE(SUM(total), 0) AS amount FROM debit_notes WHERE invoice_id = ? AND business_id = ? AND status = 'issued'");

        $result = self::compute((float)$invoice->total, $payments, $credits, $debits, (string)$invoice->status);

        $paidAt = $result['status'] === 'paid'
            ? ($invoice->paid_at ? 'paid_at' : 'NOW()')
            : 'NULL';
        DB::statement(
            "UPDATE invoices SET amount_paid = ?, amount_due = ?, status = ?, paid_at = {$paidAt}, updated_at = NOW() WHERE id = ? AND business_id = ?",
            [$result['amount_paid'], $result['amount_due'], $result['status'], $invoiceId, $businessId]
        );

        return $result;
    }
}
