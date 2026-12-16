<?php

namespace App\Task;

use App\Core\InvoiceBalance;

use App\Base\Task;
use App\Core\DB;
use App\Core\Auth;
use App\Core\InventoryStock;
use App\Tables\Payment as PaymentTable;

class Payment extends Task
{
    protected bool $useTransaction = true;
    // ── Record partial or full payment ────────────────────────────────────────

    public function record(array $input): array
    {
        $this->validate([
            'invoice_id'   => 'required|integer',
            'amount'       => 'required|numeric',
            'method'       => 'required|in:cash,upi,neft,rtgs,imps,cheque,card,netbanking,other',
            'payment_date' => 'required|date',
        ]);

        $businessId = $this->requireBusiness();
        $this->requireAnyPermission(['invoices.create', 'invoices.edit', 'payments']);
        $amount     = round((float)$input['amount'], 2);

        if ($amount <= 0) $this->fail('Payment amount must be greater than zero.');

        // Load invoice
        $invoice = DB::selectOne(
            "SELECT * FROM invoices WHERE id = ? AND business_id = ? AND deleted_at IS NULL LIMIT 1 FOR UPDATE",
            [(int)$input['invoice_id'], $businessId]
        );
        if (!$invoice) $this->fail('Invoice not found.', 404);
        if ($invoice->status === 'cancelled') $this->fail('Cannot record payment on a cancelled invoice.');
        if ($invoice->status === 'paid') $this->fail('Invoice is already fully paid.');

        $number = Sequence::finalizeInvoice((int)$invoice->id, $businessId);

        $amountDue = (float)$invoice->amount_due;
        if ($amount > $amountDue) {
            $this->fail("Payment amount (₹{$amount}) exceeds outstanding balance (₹{$amountDue}).");
        }

        // Create payment record
        $shiftId = null;
        if (!Auth::deviceId() && !empty($input['shift_id'])) {
            $shiftId = CashierShift::openPhoneShiftId($businessId, $this->userId(), $input['shift_id']);
        }
        if (Auth::deviceId()) {
            $shift = DB::selectOne("SELECT id FROM cashier_shifts WHERE business_id=? AND device_id=? AND cashier_user_id=? AND status='open' LIMIT 1", [$businessId,Auth::deviceId(),$this->userId()]);
            if (!$shift) $this->fail('Open your cashier shift before recording payment.', 409);
            $shiftId = (int)$shift->id;
        }
        $payment = PaymentTable::create([
            'business_id'  => $businessId,
            'counter_id'   => Auth::counterId(),
            'device_id'    => Auth::deviceId(),
            'shift_id'     => $shiftId,
            'cashier_user_id'=> (Auth::deviceId() || $shiftId) ? $this->userId() : null,
            'invoice_id'   => (int)$input['invoice_id'],
            'client_id'    => $invoice->client_id,
            'recorded_by'  => $this->userId(),
            'amount'       => $amount,
            'method'       => $input['method'],
            'reference'    => $input['reference']   ?? null,
            'utr_number'   => $input['utr_number']  ?? null,
            'payment_date' => $input['payment_date'],
            'note'         => $input['note']        ?? null,
        ]);

        // Update invoice balances from payments, credit notes and debit notes
        $balance = InvoiceBalance::recalc((int)$invoice->id, $businessId);
        $newPaid = $balance['amount_paid'];
        $newDue  = $balance['amount_due'];
        $status  = $balance['status'];
        InventoryStock::postDocument($businessId, (int)($invoice->location_id ?: InventoryStock::defaultLocation($businessId)), 'invoice', (int)$invoice->id, 'invoice_items', 'invoice_id', 'sale', -1, $this->userId());

        return $this->success([
            'payment_id'  => $payment->id,
            'amount_paid' => $newPaid,
            'amount_due'  => $newDue,
            'status'      => $status,
            'number'      => $number,
        ], 'Payment recorded.');
    }

    // ── Delete a payment (undo) ───────────────────────────────────────────────

    public function delete(array $input): array
    {
        $this->validate(['id' => 'required|integer']);

        $businessId = $this->requireBusiness();
        $this->requireRole(['owner', 'admin', 'accountant']);

        $payment = PaymentTable::find((int)$input['id']);
        if (!$payment || (int)$payment->business_id !== $businessId)
            $this->fail('Payment not found.', 404);

        $invoiceId = $payment->invoice_id;
        $amount    = (float)$payment->amount;
        $invoice = DB::selectOne('SELECT total, status FROM invoices WHERE id = ? AND business_id = ? AND deleted_at IS NULL FOR UPDATE', [$invoiceId, $businessId]);
        if (!$invoice) $this->fail('Invoice not found.', 404);

        DB::statement("DELETE FROM payments WHERE id = ?", [$payment->id]);

        // Recalculate invoice: keeps credit note and debit note adjustments
        InvoiceBalance::recalc((int)$invoiceId, $businessId);

        DB::statement(
            "INSERT INTO audit_log (business_id, user_id, action, entity_type, entity_id, snapshot, note)
             VALUES (?, ?, 'delete', 'payment', ?, ?, ?)",
            [
                $businessId,
                $this->userId(),
                $payment->id,
                json_encode(['invoice_id' => $invoiceId, 'amount' => $amount, 'method' => $payment->method]),
                "Payment of ₹{$amount} deleted from invoice #{$invoiceId}",
            ]
        );

        return $this->success(null, 'Payment deleted and invoice balance updated.');
    }
}
