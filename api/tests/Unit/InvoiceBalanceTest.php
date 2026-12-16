<?php

namespace Tests\Unit;

use App\Core\InvoiceBalance;
use PHPUnit\Framework\TestCase;

class InvoiceBalanceTest extends TestCase
{
    public function test_payment_then_credit_note_keeps_both(): void
    {
        // 1000 invoice, 600 paid, then a 400 credit note adjusted: fully settled
        $r = InvoiceBalance::compute(1000, 600, 400, 0, 'partial');
        $this->assertSame(['amount_paid' => 1000.0, 'amount_due' => 0.0, 'status' => 'paid'], $r);
    }

    public function test_credit_note_then_payment_keeps_both(): void
    {
        $r = InvoiceBalance::compute(1000, 300, 200, 0, 'partial');
        $this->assertSame(500.0, $r['amount_paid']);
        $this->assertSame(500.0, $r['amount_due']);
        $this->assertSame('partial', $r['status']);
    }

    public function test_debit_note_raises_amount_due(): void
    {
        $r = InvoiceBalance::compute(1000, 1000, 0, 150, 'paid');
        $this->assertSame(150.0, $r['amount_due']);
        $this->assertSame('partial', $r['status']);
    }

    public function test_deleting_last_payment_reopens_invoice(): void
    {
        $r = InvoiceBalance::compute(1000, 0, 0, 0, 'paid');
        $this->assertSame(1000.0, $r['amount_due']);
        $this->assertSame('sent', $r['status']);
    }

    public function test_overpayment_never_goes_negative(): void
    {
        $r = InvoiceBalance::compute(500, 600, 0, 0, 'sent');
        $this->assertSame(0.0, $r['amount_due']);
        $this->assertSame('paid', $r['status']);
    }

    public function test_cancelled_and_draft_status_are_kept(): void
    {
        $this->assertSame('cancelled', InvoiceBalance::compute(1000, 100, 0, 0, 'cancelled')['status']);
        $this->assertSame('draft', InvoiceBalance::compute(1000, 0, 0, 0, 'draft')['status']);
        $this->assertSame('overdue', InvoiceBalance::compute(1000, 0, 0, 0, 'overdue')['status']);
    }

    public function test_edited_total_below_paid_marks_paid(): void
    {
        // Invoice edited down from 1000 to 800 after 900 was paid
        $r = InvoiceBalance::compute(800, 900, 0, 0, 'partial');
        $this->assertSame(0.0, $r['amount_due']);
        $this->assertSame('paid', $r['status']);
    }
}
