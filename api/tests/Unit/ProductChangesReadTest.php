<?php

namespace Tests\Unit;

use App\Core\ReadAccess;
use App\Sql\Product;
use PHPUnit\Framework\TestCase;

class ProductChangesReadTest extends TestCase
{
    private function sql(): string
    {
        $query = (new Product())->changes();
        $query->assignKeys(['select_type' => 'list']);
        return (string)$query;
    }

    public function test_every_member_can_sync_items(): void
    {
        $this->assertTrue(ReadAccess::allows('Product.changes', 'cashier', ['pos']));
        $this->assertFalse(ReadAccess::allows('Product.changes', null, null));
    }

    public function test_changes_include_switched_off_items_and_stock_changes(): void
    {
        $sql = $this->sql();
        $this->assertStringContainsString('p.active', $sql);
        $this->assertStringNotContainsString('p.active = 1', $sql);
        $this->assertStringContainsString('p.updated_at >= {filter.since}', $sql);
        $this->assertStringContainsString('sb.stock_updated_at >= {filter.since}', $sql);
        $this->assertStringContainsString('NOW() AS server_time', $sql);
        $this->assertMatchesRegularExpression('/ORDER BY\s+p\.name asc, p\.id/i', $sql);
    }

    public function test_changes_leave_out_the_purchase_price(): void
    {
        $this->assertStringNotContainsString('purchase_price', $this->sql());
    }
}
