<?php

namespace Tests\Unit;

use App\Task\CashierShift;
use PHPUnit\Framework\TestCase;

class PhoneShiftTest extends TestCase
{
    public function test_a_shift_id_that_is_not_a_whole_number_is_ignored(): void
    {
        foreach (['abc', '1 OR 1=1', '', null, 1.5, ['1'], '-3'] as $bad) {
            $this->assertNull(CashierShift::openPhoneShiftId(1, 1, $bad));
        }
    }

    public function test_migration_lets_a_shift_have_no_counter_or_device(): void
    {
        $sql = file_get_contents(__DIR__ . '/../../database/migrations/042_phone_cashier_shifts.sql');
        $this->assertStringContainsString('MODIFY counter_id BIGINT UNSIGNED NULL', $sql);
        $this->assertStringContainsString('MODIFY device_id BIGINT UNSIGNED NULL', $sql);
        $this->assertStringContainsString("source ENUM('counter','phone') NOT NULL DEFAULT 'counter'", $sql);
    }

    public function test_phone_shifts_are_only_used_when_asked_for(): void
    {
        $src = file_get_contents(__DIR__ . '/../../app/Task/CashierShift.php');
        $this->assertStringContainsString("!Auth::deviceId() && (\$input['source'] ?? '') === 'phone'", $src);
        $this->assertStringContainsString('LEFT JOIN billing_counters', $src);
    }
}
