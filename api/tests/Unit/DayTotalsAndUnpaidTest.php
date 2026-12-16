<?php

namespace Tests\Unit;

use App\Core\ReadAccess;
use App\Sql\Dashboard;
use App\Sql\Invoice;
use PHPUnit\Framework\TestCase;

class DayTotalsAndUnpaidTest extends TestCase
{
    public function test_every_member_can_read_one_days_sales(): void
    {
        $this->assertTrue(ReadAccess::allows('Dashboard.today', 'cashier', ['pos']));
        $this->assertFalse(ReadAccess::allows('Dashboard.today', null, null));
    }

    public function test_one_days_sales_needs_a_date_and_skips_drafts(): void
    {
        $query = (new Dashboard())->today();
        $query->assignKeys(['select_type' => 'list']);
        $sql = (string)$query;
        $this->assertStringContainsString('i.issue_date = {filter.date}', $sql);
        $this->assertStringContainsString("NOT IN ('draft', 'cancelled')", $sql);
        $this->assertStringContainsString('i.business_id = {business_id}', $sql);
        $this->assertStringContainsString('SUM(i.total)', $sql);
    }

    public function test_invoice_list_has_an_all_unpaid_filter(): void
    {
        $query = (new Invoice())->list();
        $query->assignKeys(['select_type' => 'list']);
        $this->assertStringContainsString(
            "i.status IN ('sent', 'partial', 'overdue') AND {filter.unpaid} = 1",
            (string)$query
        );
    }
}
