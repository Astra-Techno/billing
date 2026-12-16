<?php

namespace Tests\Unit;

use App\Core\ReadAccess;
use App\Sql\Business;
use PHPUnit\Framework\TestCase;

class BusinessCounterReadTest extends TestCase
{
    public function test_every_member_can_read_the_counter_view(): void
    {
        $this->assertTrue(ReadAccess::allows('Business.counter', 'cashier', ['pos']));
        $this->assertTrue(ReadAccess::allows('Business.counter', 'staff', null));
        $this->assertFalse(ReadAccess::allows('Business.counter', null, null));
    }

    public function test_counter_view_leaves_out_bank_and_login_details(): void
    {
        $query = (new Business())->counter();
        $query->assignKeys(['select_type' => 'entity']);
        $sql = (string)$query;
        foreach (['bank_', 'ewb_', 'pan', 'cin', 'signature', 'upi_qr_image', 'b.*'] as $secret) {
            $this->assertStringNotContainsString($secret, $sql, "counter view must not select $secret");
        }
        foreach (['b.name', 'b.upi_id', 'b.gstin', 'state_name'] as $needed) {
            $this->assertStringContainsString($needed, $sql);
        }
    }
}
