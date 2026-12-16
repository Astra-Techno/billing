<?php

namespace App\Task;

use App\Core\Money;
use App\Core\InvoiceBalance;

use App\Base\Task;
use App\Core\DB;
use App\Core\Auth;
use App\Core\InventoryStock;
use App\Tables\Invoice as InvoiceTable;
use App\Tables\InvoiceItem;

class Invoice extends Task
{
    protected bool $useTransaction = true;

    // ── Create invoice ────────────────────────────────────────────────────────

    public function create(array $input): array
    {
        $this->validate([
            'client_id'    => 'nullable|integer',
            'issue_date'   => 'required|date',
            'due_date'     => 'required|date',
            'items'        => 'required',
            'invoice_type' => 'in:tax_invoice,bill_of_supply,export,retail,proforma',
        ]);

        $businessId = $this->requireBusiness(); $this->assertOwned($businessId, $input, ['client_id' => 'clients', 'quote_id' => 'quotes', 'location_id' => 'inventory_locations', 'shift_id' => 'cashier_shifts', 'items.product_id' => 'products']);
        $this->requirePermission('invoices', 'create');
        $locationId = (int)(Auth::counterLocationId() ?: ($input['location_id'] ?? InventoryStock::defaultLocation($businessId)));
        $shiftId = !empty($input['shift_id']) ? (int)$input['shift_id'] : null;
        // From the phone (no paired counter) a shift counts only while it is
        // this cashier's own open phone shift; otherwise the sale still goes
        // through, outside any shift.
        if (!Auth::deviceId() && $shiftId) $shiftId = CashierShift::openPhoneShiftId($businessId, $this->userId(), $input['shift_id']);
        if (Auth::deviceId() && !$shiftId) {
            $openShift = DB::selectOne("SELECT id FROM cashier_shifts WHERE business_id=? AND device_id=? AND cashier_user_id=? AND status='open' LIMIT 1", [$businessId,Auth::deviceId(),$this->userId()]);
            if (!$openShift) $this->fail('Open your cashier shift before billing.', 409);
            $shiftId = (int)$openShift->id;
        }
        $this->validateItems($input['items'] ?? [], $businessId);

        // Determine supply type (intra-state = CGST+SGST, inter-state = IGST)
        $clientId = !empty($input['client_id']) ? (int)$input['client_id'] : null;
        // client_id is optional — retail/walk-in invoices
        $supplyType = $this->resolveSupplyType($businessId, $clientId, $input, $locationId);

        $fy = Sequence::financialYearForDate((string)$input['issue_date']);
        $draftNumberEnabled = (int)(DB::selectOne('SELECT draft_invoice_number_enabled FROM businesses WHERE id = ?', [$businessId])->draft_invoice_number_enabled ?? 0);
        $number = $draftNumberEnabled ? Sequence::generate($businessId, 'invoice', $fy) : null;

        // Calculate totals
        $discountType  = $input['discount_type']  ?? 'percent';
        if ($discountType === 'fixed') $discountType = 'amount';
        $discountValue = (float)($input['discount_value'] ?? 0);
        $totals = $this->calculateTotals($input['items'], $supplyType, $discountType, $discountValue);

        // Snapshot location GST identity onto the invoice
        $locGstin = null; $locStateId = null;
        if ($locationId) {
            $loc = DB::selectOne("SELECT gstin, state_id FROM inventory_locations WHERE id = ? AND business_id = ? LIMIT 1", [$locationId, $businessId]);
            if ($loc) { $locGstin = $loc->gstin ?: null; $locStateId = $loc->state_id ?: null; }
        }

        $invoice = InvoiceTable::create([
            'business_id'   => $businessId,
            'location_id'   => $locationId,
            'counter_id'    => Auth::counterId(),
            'device_id'     => Auth::deviceId(),
            'pos_request_id'=> !empty($input['pos_request_id']) ? strtolower(trim($input['pos_request_id'])) : null,
            'shift_id'      => $shiftId,
            'cashier_user_id'=> (Auth::deviceId() || $shiftId) ? $this->userId() : null,
            'location_gstin'   => $locGstin,
            'location_state_id'=> $locStateId,
            'created_by'    => $this->userId(),
            'client_id'     => $clientId,
            'quote_id'      => !empty($input['quote_id']) ? (int)$input['quote_id'] : null,
            'number'        => $number,
            'invoice_type'  => $input['invoice_type']  ?? 'tax_invoice',
            'status'        => 'draft',
            'issue_date'    => $input['issue_date'],
            'due_date'      => $input['due_date'],
            'financial_year'=> $fy,
            'supply_type'   => $supplyType,
            'place_of_supply' => $input['place_of_supply'] ?? null,
            'reverse_charge'=> !empty($input['reverse_charge']) ? 1 : 0,
            'subtotal'      => $totals['subtotal'],
            'cgst_total'    => $totals['cgst_total'],
            'sgst_total'    => $totals['sgst_total'],
            'igst_total'    => $totals['igst_total'],
            'utgst_total'   => $totals['utgst_total'],
            'tax_total'     => $totals['tax_total'],
            'discount_type' => $discountType,
            'discount_value'=> $discountValue,
            'discount'      => $totals['discount'],
            'round_off'     => $totals['round_off'],
            'total'         => $totals['total'],
            'amount_paid'   => 0,
            'amount_due'    => $totals['total'],
            'is_recurring'  => !empty($input['is_recurring']) ? 1 : 0,
            'recur_every'   => $input['recur_every']   ?? null,
            'recur_period'  => $input['recur_period']  ?? null,
            'recur_ends_at' => !empty($input['recur_ends_at']) ? $input['recur_ends_at'] : null,
            'notes'         => $input['notes']         ?? null,
            'terms'         => $input['terms']         ?? null,
        ]);

        // Set next recur date
        if (!empty($input['is_recurring'])) {
            $this->setNextRecurDate((int)$invoice->id, $input['issue_date'], $input);
        }

        // Save line items
        $this->saveItems((int)$invoice->id, $input['items'], $supplyType, $totals['subtotal']);

        // Track usage
        $this->trackUsage($businessId, 'invoices_created');

        return $this->success([
            'invoice_id' => $invoice->id,
            'number'     => $number,
            'total'      => $totals['total'],
        ], 'Invoice created.');
    }

    /** Complete a POS sale atomically so invoice, payment and stock succeed together. */
    public function checkout(array $input): array
    {
        $this->validate([
            'pos_request_id' => 'required|string',
            'payment_date'   => 'required|date',
            'method'         => 'required|in:cash,upi,neft,rtgs,imps,cheque,card,netbanking,other',
        ]);
        $businessId = $this->requireBusiness();
        $requestId = strtolower(trim((string)$input['pos_request_id']));
        if (!preg_match('/^[a-f0-9-]{36}$/', $requestId)) $this->fail('Invalid POS request identity.', 422);

        $existing = DB::selectOne(
            'SELECT id,number,total,status FROM invoices WHERE business_id=? AND pos_request_id=? AND deleted_at IS NULL LIMIT 1',
            [$businessId,$requestId]
        );
        if ($existing) return $this->success(['invoice_id'=>(int)$existing->id,'number'=>$existing->number,'total'=>(float)$existing->total,'status'=>$existing->status,'replayed'=>true], 'Sale was already completed.');

        if (Auth::deviceId()) {
            $shift = DB::selectOne("SELECT id FROM cashier_shifts WHERE business_id=? AND device_id=? AND cashier_user_id=? AND status='open' LIMIT 1 FOR UPDATE", [$businessId,Auth::deviceId(),$this->userId()]);
            if (!$shift) $this->fail('Open your cashier shift before taking payment.', 409);
            $input['shift_id'] = (int)$shift->id;
        }

        $created = $this->create(array_merge($input, ['pos_request_id'=>$requestId]));
        $invoiceId = (int)$created['data']['invoice_id'];
        $this->input = array_merge($input, ['id'=>$invoiceId]);
        $paid = $this->markPaid($this->input);
        return $this->success([
            'invoice_id'=>$invoiceId,
            'number'=>$paid['data']['number'] ?? null,
            'total'=>$created['data']['total'] ?? null,
            'status'=>'paid',
            'replayed'=>false,
        ], 'Sale completed successfully.');
    }

    // ── Update invoice (only draft) ───────────────────────────────────────────

    public function update(array $input): array
    {
        $this->validate([
            'id'        => 'required|integer',
            'client_id' => 'nullable|integer',
            'items'     => 'required',
            'invoice_type' => 'in:tax_invoice,bill_of_supply,export,retail,proforma',
        ]);

        $businessId = $this->requireBusiness(); $this->assertOwned($businessId, $input, ['client_id' => 'clients', 'location_id' => 'inventory_locations', 'items.product_id' => 'products']);
        $this->requirePermission('invoices', 'edit');
        $invoice    = $this->findInvoice((int)$input['id'], $businessId);

        if (in_array($invoice->status, ['cancelled'], true))
            $this->fail('Cancelled invoices cannot be edited.');

        $wasSent = $invoice->status !== 'draft';
        $before  = [
            'status'   => $invoice->status,
            'total'    => (float)$invoice->total,
            'client_id'=> $invoice->client_id,
            'items'    => DB::select('SELECT description, quantity, unit_price, discount_pct, gst_rate, total FROM invoice_items WHERE invoice_id = ? ORDER BY sort_order', [$invoice->id]),
        ];

        $this->validateItems($input['items'] ?? [], $businessId);
        $clientId   = !empty($input['client_id']) ? (int)$input['client_id'] : null;
        $locationId = (int)(Auth::counterLocationId() ?: ($input['location_id'] ?? $invoice->location_id ?? 0));
        // client_id is optional — retail/walk-in invoices
        $supplyType    = $this->resolveSupplyType($businessId, $clientId, $input, $locationId);
        $discountType  = $input['discount_type']  ?? 'percent';
        if ($discountType === 'fixed') $discountType = 'amount';
        $discountValue = (float)($input['discount_value'] ?? 0);
        $totals        = $this->calculateTotals($input['items'], $supplyType, $discountType, $discountValue);

        // Snapshot location GST identity
        $locGstin = null; $locStateId = null;
        if ($locationId) {
            $loc = DB::selectOne("SELECT gstin, state_id FROM inventory_locations WHERE id = ? AND business_id = ? LIMIT 1", [$locationId, $businessId]);
            if ($loc) { $locGstin = $loc->gstin ?: null; $locStateId = $loc->state_id ?: null; }
        }

        // For sent/partial/overdue invoices: recalculate amount_due based on existing payments
        $amountPaid = (float)($invoice->amount_paid ?? 0);
        $newAmountDue = Money::round($totals['total'] - $amountPaid, 2);
        if ($newAmountDue < 0) $newAmountDue = 0;
        $newStatus = $invoice->status;
        if ($wasSent) {
            if ($newAmountDue <= 0) $newStatus = 'paid';
            elseif ($amountPaid > 0) $newStatus = 'partial';
        }

        $invoice->fill([
            'client_id'      => $clientId,
            'location_id'    => $locationId,
            'location_gstin'    => $locGstin,
            'location_state_id' => $locStateId,
            'invoice_type'   => $input['invoice_type']    ?? $invoice->invoice_type,
            'issue_date'     => $input['issue_date']      ?? $invoice->issue_date,
            'due_date'       => $input['due_date']        ?? $invoice->due_date,
            'supply_type'    => $supplyType,
            'place_of_supply'=> $input['place_of_supply'] ?? $invoice->place_of_supply,
            'reverse_charge' => !empty($input['reverse_charge']) ? 1 : 0,
            'subtotal'       => $totals['subtotal'],
            'cgst_total'     => $totals['cgst_total'],
            'sgst_total'     => $totals['sgst_total'],
            'igst_total'     => $totals['igst_total'],
            'utgst_total'    => $totals['utgst_total'],
            'tax_total'      => $totals['tax_total'],
            'discount_type'  => $discountType,
            'discount_value' => $discountValue,
            'discount'       => $totals['discount'],
            'round_off'      => $totals['round_off'],
            'total'          => $totals['total'],
            'amount_due'     => $newAmountDue,
            'status'         => $newStatus,
            'notes'          => $input['notes']           ?? $invoice->notes,
            'terms'          => $input['terms']           ?? $invoice->terms,
        ]);
        $invoice->save();

        // Reverse stock movements for sent invoices before replacing items
        if ($wasSent) {
            InventoryStock::reverseDocument($businessId, 'invoice', (int)$invoice->id, $this->userId());
        }

        // Replace items
        DB::statement("DELETE FROM invoice_items WHERE invoice_id = ?", [$invoice->id]);
        $this->saveItems((int)$invoice->id, $input['items'], $supplyType, $totals['subtotal']);

        // Re-post stock movements for sent invoices
        if ($wasSent) {
            InventoryStock::postDocument($businessId, (int)($locationId ?: InventoryStock::defaultLocation($businessId)), 'invoice', (int)$invoice->id, 'invoice_items', 'invoice_id', 'sale', -1, $this->userId());
        }

        // Balance from payments, credit notes and debit notes
        InvoiceBalance::recalc((int)$invoice->id, $businessId);

        // An invoice the customer may already have is being changed: keep a record
        if ($wasSent) {
            DB::statement(
                "INSERT INTO audit_log (business_id, user_id, action, entity_type, entity_id, snapshot, note)
                 VALUES (?, ?, 'update', 'invoice', ?, ?, ?)",
                [
                    $businessId,
                    $this->userId(),
                    $invoice->id,
                    json_encode(['before' => $before, 'after_total' => $totals['total']]),
                    'Invoice ' . ($invoice->number ?: '#' . $invoice->id) . ' edited after it was ' . $before['status'],
                ]
            );
        }

        return $this->success(['invoice_id' => $invoice->id], 'Invoice updated.');
    }

    // ── Mark as sent ──────────────────────────────────────────────────────────

    public function markSent(array $input): array
    {
        $this->validate(['id' => 'required|integer']);

        $businessId = $this->requireBusiness();
        $this->requirePermission('invoices', 'edit');
        $invoice    = $this->findInvoice((int)$input['id'], $businessId);

        if (in_array($invoice->status, ['cancelled','paid'], true))
            $this->fail('Cannot send a cancelled or fully paid invoice.');

        $number = Sequence::finalizeInvoice((int)$invoice->id, $businessId);

        DB::statement(
            "UPDATE invoices SET status = 'sent', sent_at = NOW() WHERE id = ?",
            [$invoice->id]
        );
        InventoryStock::postDocument($businessId, (int)($invoice->location_id ?: InventoryStock::defaultLocation($businessId)), 'invoice', (int)$invoice->id, 'invoice_items', 'invoice_id', 'sale', -1, $this->userId());

        return $this->success(['invoice_id' => $invoice->id, 'number' => $number], 'Invoice marked as sent.');
    }

    // ── Record payment (shortcut — full payment) ──────────────────────────────

    public function markPaid(array $input): array
    {
        $this->validate([
            'id'           => 'required|integer',
            'payment_date' => 'required|date',
            'method'       => 'required|in:cash,upi,neft,rtgs,imps,cheque,card,netbanking,other',
        ]);

        $businessId = $this->requireBusiness();
        $this->requirePermission('invoices', 'edit');
        $invoice    = $this->findInvoice((int)$input['id'], $businessId);

        if ($invoice->status === 'cancelled')
            $this->fail('Cannot mark a cancelled invoice as paid.');
        if ($invoice->status === 'paid')
            $this->fail('Invoice is already fully paid.');

        $number = Sequence::finalizeInvoice((int)$invoice->id, $businessId);

        $amountDue = (float)$invoice->amount_due;

        // Record payment
        DB::statement(
            "INSERT INTO payments
                (business_id, counter_id, device_id, shift_id, cashier_user_id, invoice_id, client_id, recorded_by, amount, method, reference, utr_number, payment_date, created_at, updated_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW(), NOW())",
            [
                $businessId,
                Auth::counterId(),
                Auth::deviceId(),
                $invoice->shift_id ?? null,
                Auth::deviceId() ? $this->userId() : null,
                $invoice->id,
                $invoice->client_id,
                $this->userId(),
                $amountDue,
                $input['method'],
                $input['reference']  ?? null,
                $input['utr_number'] ?? null,
                $input['payment_date'],
            ]
        );

        // Update invoice
        DB::statement(
            "UPDATE invoices
             SET amount_paid = total, amount_due = 0,
                 status = 'paid', paid_at = NOW()
             WHERE id = ?",
            [$invoice->id]
        );
        InventoryStock::postDocument($businessId, (int)($invoice->location_id ?: InventoryStock::defaultLocation($businessId)), 'invoice', (int)$invoice->id, 'invoice_items', 'invoice_id', 'sale', -1, $this->userId());

        return $this->success(['invoice_id' => $invoice->id, 'number' => $number], 'Invoice marked as paid.');
    }

    // ── Bulk mark as paid ─────────────────────────────────────────────────────

    public function bulkMarkPaid(array $input): array
    {
        $this->validate([
            'ids'          => 'required',
            'payment_date' => 'required|date',
            'method'       => 'required|in:cash,upi,neft,rtgs,imps,cheque,card,netbanking,other',
        ]);

        $businessId = $this->requireBusiness();
        $this->requirePermission('invoices', 'edit');
        $ids = array_values(array_filter(array_map('intval', (array)$input['ids'])));
        if (empty($ids)) $this->fail('No invoices selected.');

        $ph = implode(',', array_fill(0, count($ids), '?'));

        $invoices = DB::select(
            "SELECT id, client_id, amount_due FROM invoices
             WHERE id IN ($ph) AND business_id = ?
               AND deleted_at IS NULL
               AND status NOT IN ('cancelled','paid') AND amount_due > 0",
            [...$ids, $businessId]
        );

        if (empty($invoices)) $this->fail('No eligible invoices (all already paid or cancelled).');

        foreach ($invoices as $inv) {
            Sequence::finalizeInvoice((int)$inv->id, $businessId);
            $fullInvoice = $this->findInvoice((int)$inv->id, $businessId);
            InventoryStock::postDocument($businessId, (int)($fullInvoice->location_id ?: InventoryStock::defaultLocation($businessId)), 'invoice', (int)$fullInvoice->id, 'invoice_items', 'invoice_id', 'sale', -1, $this->userId());
            DB::statement(
                "INSERT INTO payments
                 (business_id, counter_id, device_id, shift_id, cashier_user_id, invoice_id, client_id, recorded_by, amount, method, payment_date, created_at, updated_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW(), NOW())",
                [$businessId, Auth::counterId(), Auth::deviceId(), $fullInvoice->shift_id ?? null, Auth::deviceId() ? $this->userId() : null, $inv->id, $inv->client_id, $this->userId(),
                 (float)$inv->amount_due, $input['method'], $input['payment_date']]
            );
            DB::statement(
                "UPDATE invoices
                 SET amount_paid = total, amount_due = 0, status = 'paid', paid_at = NOW()
                 WHERE id = ?",
                [$inv->id]
            );
        }

        return $this->success(['updated' => count($invoices)],
            count($invoices) . ' invoice(s) marked as paid.');
    }

    // ── Bulk mark as sent ─────────────────────────────────────────────────────

    public function bulkMarkSent(array $input): array
    {
        $this->validate(['ids' => 'required']);

        $businessId = $this->requireBusiness();
        $this->requirePermission('invoices', 'edit');
        $ids = array_values(array_filter(array_map('intval', (array)$input['ids'])));
        if (empty($ids)) $this->fail('No invoices selected.');

        $ph = implode(',', array_fill(0, count($ids), '?'));

        $stockInvoices = DB::select("SELECT id, location_id FROM invoices WHERE id IN ($ph) AND business_id = ? AND status NOT IN ('cancelled','paid')", [...$ids, $businessId]);
        foreach ($stockInvoices as $stockInvoice) {
            Sequence::finalizeInvoice((int)$stockInvoice->id, $businessId);
            InventoryStock::postDocument($businessId, (int)($stockInvoice->location_id ?: InventoryStock::defaultLocation($businessId)), 'invoice', (int)$stockInvoice->id, 'invoice_items', 'invoice_id', 'sale', -1, $this->userId());
        }

        DB::statement(
            "UPDATE invoices
             SET status = 'sent', sent_at = COALESCE(sent_at, NOW())
             WHERE id IN ($ph) AND business_id = ?
               AND status NOT IN ('cancelled','paid')",
            [...$ids, $businessId]
        );

        return $this->success(null, 'Invoices marked as sent.');
    }

    // ── Cancel invoice ────────────────────────────────────────────────────────

    public function cancel(array $input): array
    {
        $this->validate(['id' => 'required|integer']);

        $businessId = $this->requireBusiness();
        $this->requireRole(['owner', 'admin']);
        $this->requirePermission('invoices', 'edit');
        $invoice    = $this->findInvoice((int)$input['id'], $businessId);

        if ($invoice->status === 'cancelled') $this->fail('Already cancelled.');
        if ($invoice->status === 'paid')      $this->fail('Cannot cancel a paid invoice. Issue a credit note instead.');

        DB::statement(
            "UPDATE invoices SET status = 'cancelled' WHERE id = ?",
            [$invoice->id]
        );
        InventoryStock::reverseDocument($businessId, 'invoice', (int)$invoice->id, $this->userId());

        DB::statement(
            "INSERT INTO audit_log (business_id, user_id, action, entity_type, entity_id, snapshot, note)
             VALUES (?, ?, 'cancel', 'invoice', ?, ?, ?)",
            [
                $businessId,
                $this->userId(),
                $invoice->id,
                json_encode([
                    'number' => $invoice->number,
                    'status' => $invoice->status,
                    'total'  => $invoice->total,
                    'client' => $invoice->client_id,
                ]),
                "Invoice {$invoice->number} cancelled",
            ]
        );

        return $this->success(null, 'Invoice cancelled.');
    }

    // ── Delete draft invoice ──────────────────────────────────────────────────

    public function delete(array $input): array
    {
        $this->validate(['id' => 'required|integer']);

        $businessId = $this->requireBusiness();
        $this->requireRole(['owner']);
        $this->requirePermission('invoices', 'delete');
        $invoice    = $this->findInvoice((int)$input['id'], $businessId);

        $creditNotes = (int)(DB::selectOne(
            "SELECT COUNT(*) AS c FROM credit_notes WHERE invoice_id = ?",
            [$invoice->id]
        )->c ?? 0);
        if ($creditNotes > 0)
            $this->fail('Cannot delete — credit notes exist for this invoice.');

        // Delete associated payments first
        DB::statement("DELETE FROM payments WHERE invoice_id = ?", [$invoice->id]);

        if (!$invoice->delete())
            $this->fail('Could not delete invoice.');

        // Free up the invoice number so it can be reused
        if ($invoice->number) {
            DB::statement(
                "UPDATE invoices SET number = CONCAT(number, '_DEL_', id) WHERE id = ? AND deleted_at IS NOT NULL",
                [$invoice->id]
            );
        }

        DB::statement(
            "INSERT INTO audit_log (business_id, user_id, action, entity_type, entity_id, snapshot, note)
             VALUES (?, ?, 'delete', 'invoice', ?, ?, ?)",
            [
                $businessId,
                $this->userId(),
                $invoice->id,
                json_encode(['number' => $invoice->number, 'total' => $invoice->total, 'status' => $invoice->status]),
                "Invoice {$invoice->number} deleted",
            ]
        );

        return $this->success(null, 'Invoice deleted.');
    }

    // ── Duplicate invoice ─────────────────────────────────────────────────────

    public function duplicate(array $input): array
    {
        $this->validate(['id' => 'required|integer']);

        $businessId = $this->requireBusiness();
        $this->requirePermission('invoices', 'create');
        $original   = $this->findInvoice((int)$input['id'], $businessId);

        $today   = date('Y-m-d');
        $fy      = Sequence::financialYearForDate($today);
        $draftNumberEnabled = (int)(DB::selectOne('SELECT draft_invoice_number_enabled FROM businesses WHERE id = ?', [$businessId])->draft_invoice_number_enabled ?? 0);
        $number  = $draftNumberEnabled ? Sequence::generate($businessId, 'invoice', $fy) : null;

        // Clone invoice
        $newInvoice = InvoiceTable::create([
            'business_id'    => $businessId,
            'location_id'    => Auth::counterLocationId() ?: $original->location_id,
            'counter_id'     => Auth::counterId(),
            'device_id'      => Auth::deviceId(),
            'shift_id'       => Auth::deviceId() ? (DB::selectOne("SELECT id FROM cashier_shifts WHERE business_id=? AND device_id=? AND cashier_user_id=? AND status='open' LIMIT 1", [$businessId,Auth::deviceId(),$this->userId()])->id ?? null) : null,
            'cashier_user_id'=> Auth::deviceId() ? $this->userId() : null,
            'created_by'     => $this->userId(),
            'client_id'      => $original->client_id,
            'number'         => $number,
            'invoice_type'   => $original->invoice_type,
            'status'         => 'draft',
            'issue_date'     => $today,
            'due_date'       => date('Y-m-d', strtotime($today . " +{$original->credit_days} days")),
            'financial_year' => $fy,
            'supply_type'    => $original->supply_type,
            'place_of_supply'=> $original->place_of_supply,
            'reverse_charge' => $original->reverse_charge,
            'subtotal'       => $original->subtotal,
            'cgst_total'     => $original->cgst_total,
            'sgst_total'     => $original->sgst_total,
            'igst_total'     => $original->igst_total,
            'utgst_total'    => $original->utgst_total,
            'tax_total'      => $original->tax_total,
            'discount_type'  => $original->discount_type ?? 'percent',
            'discount_value' => $original->discount_value ?? 0,
            'discount'       => $original->discount,
            'round_off'      => $original->round_off,
            'total'          => $original->total,
            'amount_paid'    => 0,
            'amount_due'     => $original->total,
            'notes'          => $original->notes,
            'terms'          => $original->terms,
        ]);

        // Clone items
        $items = DB::select(
            "SELECT * FROM invoice_items WHERE invoice_id = ? ORDER BY sort_order",
            [$original->id]
        );
        foreach ($items as $item) {
            InvoiceItem::create([
                'invoice_id'   => $newInvoice->id,
                'product_id'   => $item->product_id,
                'description'  => $item->description,
                'hsn_sac'      => $item->hsn_sac,
                'unit'         => $item->unit,
                'quantity'     => $item->quantity,
                'unit_price'   => $item->unit_price,
                'discount_pct' => $item->discount_pct,
                'discount_amt' => $item->discount_amt,
                'taxable_amt'  => $item->taxable_amt,
                'gst_rate'     => $item->gst_rate,
                'cgst_rate'    => $item->cgst_rate,
                'sgst_rate'    => $item->sgst_rate,
                'igst_rate'    => $item->igst_rate,
                'utgst_rate'   => $item->utgst_rate,
                'cgst_amt'     => $item->cgst_amt,
                'sgst_amt'     => $item->sgst_amt,
                'igst_amt'     => $item->igst_amt,
                'utgst_amt'    => $item->utgst_amt,
                'total'        => $item->total,
                'sort_order'   => $item->sort_order,
            ]);
        }

        return $this->success([
            'invoice_id' => $newInvoice->id,
            'number'     => $number,
        ], 'Invoice duplicated as draft.');
    }

    // ── Generate recurring invoice ────────────────────────────────────────────

    public function generateRecurring(array $input): array
    {
        $this->validate(['id' => 'required|integer']);

        $businessId = $this->requireBusiness();
        $this->requirePermission('invoices', 'create');
        $template   = $this->findInvoice((int)$input['id'], $businessId);

        if (!$template->is_recurring) $this->fail('This is not a recurring invoice.');

        $result = $this->duplicate(['id' => $template->id]);
        $newId  = $result['data']['invoice_id'];

        // Update next recur date on template
        $nextDate = $this->computeNextDate(
            $template->next_recur_date ?? date('Y-m-d'),
            (int)$template->recur_every,
            $template->recur_period
        );
        DB::statement(
            "UPDATE invoices SET next_recur_date = ? WHERE id = ?",
            [$nextDate, $template->id]
        );

        return $this->success(['invoice_id' => $newId, 'next_recur_date' => $nextDate], 'Recurring invoice generated.');
    }

    // ── Generate PDF and stream to browser ───────────────────────────────────

    public function pdf(array $input): never
    {
        $id         = (int)($input['id'] ?? 0);
        $businessId = $this->requireBusiness();

        if (!$id) $this->fail('Invoice ID required.', 422);

        $renderer = new \App\Controllers\InvoicePdfController();
        [$pdfBytes, $filename] = $renderer->generatePdf($id, $businessId);

        if ($pdfBytes === null) $this->fail('Invoice not found.', 404);

        header('Content-Type: application/pdf');
        header('Content-Disposition: attachment; filename="' . $filename . '"');
        header('Content-Length: ' . strlen($pdfBytes));
        echo $pdfBytes;
        exit;
    }

    // ── Update overdue statuses (run via cron) ────────────────────────────────

    public function updateOverdue(array $input): array
    {
        // Only the signed-in business's own invoices
        $businessId = $this->requireBusiness();
        $this->requirePermission('invoices', 'edit');
        DB::statement(
            "UPDATE invoices
             SET status = 'overdue'
             WHERE business_id = ?
               AND status IN ('sent','partial')
               AND due_date < CURDATE()
               AND deleted_at IS NULL",
            [$businessId]
        );

        return $this->success(null, 'Overdue statuses updated.');
    }

    // ── Private helpers ───────────────────────────────────────────────────────

    private function findInvoice(int $id, int $businessId): object
    {
        if (DB::getPdo()->inTransaction()) {
            DB::selectOne('SELECT id FROM invoices WHERE id = ? AND business_id = ? FOR UPDATE', [$id, $businessId]);
        }
        $invoice = InvoiceTable::find($id);
        if (!$invoice || (int)$invoice->business_id !== $businessId)
            $this->fail('Invoice not found.', 404);
        if (!empty($invoice->deleted_at))
            $this->fail('Invoice not found.', 404);
        return $invoice;
    }

    private function validateItems(array $items, int $businessId = 0): void
    {
        if (empty($items)) $this->fail('At least one item is required.');
        $this->validateRates($items, $businessId);
        $productIds = [];
        foreach ($items as $i => $item) {
            if (empty($item['description'])) $this->fail("Item " . ($i + 1) . ": description is required.");
            if (!isset($item['quantity']) || (float)$item['quantity'] <= 0) $this->fail("Item " . ($i + 1) . ": quantity must be > 0.");
            if (!isset($item['unit_price']) || !is_numeric($item['unit_price']) || (float)$item['unit_price'] < 0)
                $this->fail("Item " . ($i + 1) . ": unit price must be zero or greater.");
            if (!empty($item['product_id'])) {
                $productId = (int)$item['product_id'];
                if (isset($productIds[$productId]))
                    $this->fail("Item " . ($i + 1) . ": this product is already included. Increase its quantity instead.");
                $productIds[$productId] = true;
            }
        }
    }

    /**
     * Determine intra vs inter-state supply.
     * Intra-state → CGST + SGST
     * Inter-state → IGST
     * Uses business state vs client state.
     */
    private function resolveSupplyType(int $businessId, ?int $clientId, array $input, int $locationId = 0): string
    {
        // Allow explicit override
        if (!empty($input['supply_type'])) {
            if (!in_array($input['supply_type'], ['intra', 'inter'], true))
                $this->fail('Supply type must be intra or inter.', 422);
            return $input['supply_type'];
        }

        // Use location state_id if set, otherwise fall back to business state_id
        $sellerStateId = null;
        if ($locationId) {
            $loc = DB::selectOne("SELECT state_id FROM inventory_locations WHERE id = ? AND business_id = ? LIMIT 1", [$locationId, $businessId]);
            if ($loc && $loc->state_id) $sellerStateId = $loc->state_id;
        }
        if (!$sellerStateId) {
            $business = DB::selectOne("SELECT state_id FROM businesses WHERE id = ? LIMIT 1", [$businessId]);
            $sellerStateId = $business->state_id ?? null;
        }

        $client = DB::selectOne("SELECT state_id FROM clients WHERE id = ? AND business_id = ? LIMIT 1", [$clientId, $businessId]);

        if (!$sellerStateId || !$client) return 'intra';

        return ($sellerStateId == $client->state_id) ? 'intra' : 'inter';
    }

    /**
     * Calculate all GST totals from items array.
     */
    private function calculateTotals(array $items, string $supplyType, string $discountType = 'percent', float $discountValue = 0): array
    {
        if (!in_array($discountType, ['percent','amount'], true) || $discountValue < 0 || !is_finite($discountValue))
            $this->fail('Invalid invoice discount.', 422);
        $grossSubtotal    = 0;
        $itemDiscountTotal = 0;
        $cgstTotal  = 0;
        $sgstTotal  = 0;
        $igstTotal  = 0;
        $utgstTotal = 0;

        // First pass: compute gross subtotal and per-item discounts
        foreach ($items as $item) {
            $qty     = (float)($item['quantity']   ?? 1);
            $price   = (float)($item['unit_price'] ?? 0);
            $discPct = (float)($item['discount_pct'] ?? 0);
            $lineGross = $qty * $price;
            $lineDisc  = Money::round($lineGross * (min($discPct, 100) / 100), 2);
            $grossSubtotal    += $lineGross;
            $itemDiscountTotal += $lineDisc;
        }

        $afterItemDiscount = Money::round($grossSubtotal - $itemDiscountTotal, 2);

        // Invoice-level discount on amount after item discounts
        if ($discountType === 'percent') {
            $invoiceDiscount = Money::round($afterItemDiscount * (min($discountValue, 100) / 100), 2);
        } else {
            $invoiceDiscount = Money::round(min($discountValue, $afterItemDiscount), 2);
        }

        $discount = Money::round($itemDiscountTotal + $invoiceDiscount, 2);
        $subtotal = Money::round($afterItemDiscount - $invoiceDiscount, 2);

        // Allocate taxable values identically to saved items, including the final cent remainder.
        $allocated = 0;
        foreach ($items as $index => $item) {
            $qty     = (float)($item['quantity']   ?? 1);
            $price   = (float)($item['unit_price'] ?? 0);
            $discPct = (float)($item['discount_pct'] ?? 0);
            $gstRate = (float)($item['gst_rate']   ?? 0);
            $lineGross = $qty * $price;
            $lineAfterItemDisc = $lineGross - Money::round($lineGross * (min($discPct, 100) / 100), 2);
            $ratio     = $afterItemDiscount > 0 ? $lineAfterItemDisc / $afterItemDiscount : 0;
            $taxable = Money::round($subtotal * $ratio, 2);
            if ($index === array_key_last($items)) $taxable = Money::round($subtotal - $allocated, 2);
            $allocated += $taxable;

            if ($supplyType === 'intra') {
                $cgstAmt   = Money::round($taxable * ($gstRate / 2 / 100), 2);
                $sgstAmt   = Money::round($taxable * ($gstRate / 2 / 100), 2);
                $cgstTotal += $cgstAmt;
                $sgstTotal += $sgstAmt;
            } elseif ($supplyType === 'inter') {
                $igstAmt   = Money::round($taxable * ($gstRate / 100), 2);
                $igstTotal += $igstAmt;
            }
        }

        // Same order of rounding as calcInvoice() in src/utils/invoice.js
        $cgstTotal  = Money::round2($cgstTotal);
        $sgstTotal  = Money::round2($sgstTotal);
        $igstTotal  = Money::round2($igstTotal);
        $utgstTotal = Money::round2($utgstTotal);
        $taxTotal = Money::round2($cgstTotal + $sgstTotal + $igstTotal + $utgstTotal);
        $rawTotal = $subtotal + $taxTotal;
        $total    = Money::round($rawTotal);
        $roundOff = Money::round($total - $rawTotal, 2);

        return compact('subtotal', 'cgstTotal', 'sgstTotal', 'igstTotal', 'utgstTotal', 'taxTotal', 'discount', 'total', 'roundOff') + [
            'cgst_total'  => $cgstTotal,
            'sgst_total'  => $sgstTotal,
            'igst_total'  => $igstTotal,
            'utgst_total' => $utgstTotal,
            'tax_total'   => $taxTotal,
            'round_off'   => $roundOff,
        ];
    }

    private function saveItems(int $invoiceId, array $items, string $supplyType, float $discountedSubtotal): void
    {
        // Compute after-item-discount total for proportional invoice-level discount allocation
        $afterItemDiscount = 0;
        foreach ($items as $item) {
            $qty     = (float)($item['quantity']   ?? 1);
            $price   = (float)($item['unit_price'] ?? 0);
            $discPct = (float)($item['discount_pct'] ?? 0);
            $lineGross = $qty * $price;
            $afterItemDiscount += $lineGross - Money::round($lineGross * (min($discPct, 100) / 100), 2);
        }

        $rows = [];
        $allocated = 0;
        foreach ($items as $i => $item) {
            $qty     = (float)($item['quantity']    ?? 1);
            $price   = (float)($item['unit_price']  ?? 0);
            $discPct = (float)($item['discount_pct'] ?? 0);
            $gstRate = (float)($item['gst_rate']    ?? 0);

            $lineGross = $qty * $price;
            $itemDiscAmt = Money::round($lineGross * (min($discPct, 100) / 100), 2);
            $lineAfterItemDisc = $lineGross - $itemDiscAmt;
            $ratio = $afterItemDiscount > 0 ? $lineAfterItemDisc / $afterItemDiscount : 0;
            $taxable = Money::round($discountedSubtotal * $ratio, 2);
            if ($i === array_key_last($items)) $taxable = Money::round($discountedSubtotal - $allocated, 2);
            $allocated += $taxable;

            $cgstRate = $sgstRate = $igstRate = $utgstRate = 0.0;
            $cgstAmt  = $sgstAmt  = $igstAmt  = $utgstAmt  = 0.0;

            if ($supplyType === 'intra') {
                $cgstRate = $sgstRate = $gstRate / 2;
                $cgstAmt  = Money::round($taxable * ($cgstRate / 100), 2);
                $sgstAmt  = Money::round($taxable * ($sgstRate / 100), 2);
            } elseif ($supplyType === 'inter') {
                $igstRate = $gstRate;
                $igstAmt  = Money::round($taxable * ($igstRate / 100), 2);
            }

            $total = $taxable + $cgstAmt + $sgstAmt + $igstAmt + $utgstAmt;

            $rows[] = [
                'invoice_id'   => $invoiceId,
                'product_id'   => !empty($item['product_id']) ? (int)$item['product_id'] : null,
                'description'  => $item['description'],
                'hsn_sac'      => $item['hsn_sac'] ?? null,
                'unit'         => $item['unit']     ?? 'Nos',
                'quantity'     => $qty,
                'unit_price'   => $price,
                'discount_pct' => $discPct,
                'discount_amt' => Money::round($lineGross - $taxable, 2),
                'taxable_amt'  => $taxable,
                'gst_rate'     => $gstRate,
                'cgst_rate'    => $cgstRate,
                'sgst_rate'    => $sgstRate,
                'igst_rate'    => $igstRate,
                'utgst_rate'   => $utgstRate,
                'cgst_amt'     => $cgstAmt,
                'sgst_amt'     => $sgstAmt,
                'igst_amt'     => $igstAmt,
                'utgst_amt'    => $utgstAmt,
                'total'        => $total,
                'sort_order'   => $i,
            ];
        }

        InvoiceItem::bulkInsert($rows);
    }

    private function setNextRecurDate(int $invoiceId, string $fromDate, array $input): void
    {
        $nextDate = $this->computeNextDate(
            $fromDate,
            (int)($input['recur_every'] ?? 1),
            $input['recur_period'] ?? 'month'
        );
        DB::statement(
            "UPDATE invoices SET next_recur_date = ? WHERE id = ?",
            [$nextDate, $invoiceId]
        );
    }

    private function computeNextDate(string $fromDate, int $every, string $period): string
    {
        $map = ['week' => 'week', 'month' => 'month', 'quarter' => 'month', 'year' => 'year'];
        $mul = $period === 'quarter' ? $every * 3 : $every;
        return date('Y-m-d', strtotime("{$fromDate} +{$mul} {$map[$period]}"));
    }

    private function trackUsage(int $businessId, string $metric): void
    {
        $period = date('Y-m');
        DB::statement(
            "INSERT INTO usage_logs (business_id, metric, period, value)
             VALUES (?, ?, ?, 1)
             ON DUPLICATE KEY UPDATE value = value + 1",
            [$businessId, $metric, $period]
        );
    }
}
