<?php

namespace Tests\Unit;

use App\Sql\Report;
use PHPUnit\Framework\TestCase;

class ReportReadTest extends TestCase
{
    public function test_profit_and_loss_leaves_out_draft_and_cancelled_bills(): void
    {
        $query = (new Report())->profitLoss();
        $query->assignKeys(['select_type' => 'list']);
        $sql = (string)$query;
        $this->assertStringContainsString("i.status NOT IN ('draft', 'cancelled')", $sql);
        $this->assertStringContainsString('{financial_year}', $sql);
    }
}
