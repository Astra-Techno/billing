<?php

namespace Tests\Unit;

use App\Controllers\SqlController;
use App\Core\ReadAccess;
use PHPUnit\Framework\TestCase;

class ReadAccessTest extends TestCase
{
    public function test_unlisted_reads_are_refused_even_for_owners(): void
    {
        $this->assertFalse(ReadAccess::allows('User.list', 'owner', null));
        $this->assertFalse(ReadAccess::allows('Admin.users', 'owner', null));
        $this->assertFalse(ReadAccess::allows('Business.withPlan', 'admin', null));
    }

    public function test_non_members_are_refused(): void
    {
        $this->assertFalse(ReadAccess::allows('Client.list', null, null));
        $this->assertFalse(ReadAccess::allows('Client.list', '', null));
    }

    public function test_owner_and_admin_can_read_listed_data(): void
    {
        $this->assertTrue(ReadAccess::allows('Expense.list', 'owner', null));
        $this->assertTrue(ReadAccess::allows('Expense.list', 'admin', []));
    }

    public function test_reference_data_open_to_every_member(): void
    {
        $this->assertTrue(ReadAccess::allows('Product.options', 'staff', null));
        $this->assertTrue(ReadAccess::allows('Client.all', 'cashier', ['pos']));
    }

    public function test_member_without_permissions_sees_dashboard_data_only(): void
    {
        $this->assertTrue(ReadAccess::allows('Invoice.list', 'staff', null));
        $this->assertFalse(ReadAccess::allows('Expense.list', 'staff', null));
    }

    public function test_member_permission_opens_its_page(): void
    {
        $this->assertTrue(ReadAccess::allows('Expense.list', 'staff', ['expenses']));
        $this->assertFalse(ReadAccess::allows('Expense.list', 'staff', ['invoices']));
    }

    public function test_only_public_read_is_states(): void
    {
        $this->assertSame(['IndianState.all'], ReadAccess::PUBLIC);
    }

    public function test_credit_note_reads_follow_credit_note_permission(): void
    {
        foreach (['CreditNote.list', 'CreditNote.entity', 'CreditNote.items'] as $read) {
            $this->assertTrue(ReadAccess::allows($read, 'owner', null));
            $this->assertTrue(ReadAccess::allows($read, 'staff', ['credit_notes']));
            $this->assertFalse(ReadAccess::allows($read, 'staff', ['expenses']));
        }
    }

    public function test_secret_columns_are_removed(): void
    {
        $rows = SqlController::redact([
            ['id' => 1, 'name' => 'A', 'password' => 'x', 'ewb_password' => 'y'],
            ['id' => 2, 'name' => 'B', 'token' => 'z'],
        ]);
        $this->assertSame([['id' => 1, 'name' => 'A'], ['id' => 2, 'name' => 'B']], $rows);
        $this->assertSame(['id' => 3], SqlController::redactRow(['id' => 3, 'api_key' => 'k']));
    }
}
