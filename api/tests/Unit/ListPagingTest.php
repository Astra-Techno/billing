<?php

namespace Tests\Unit;

use App\Controllers\SqlController;
use App\Sql\Product;
use PHPUnit\Framework\TestCase;

/**
 * list/{name} used to answer only the first 50 rows when the caller sent no
 * limit, so shops with more items saw 50 of them in pickers and bills with
 * more than 50 lines lost the rest.
 */
class ListPagingTest extends TestCase
{
    private function productSql(array $input): string
    {
        $query = (new Product())->list();
        $query->assignKeys(SqlController::pageInput($input + ['select_type' => 'list']));
        return (string)$query;
    }

    public function test_no_limit_returns_the_whole_list(): void
    {
        $input = SqlController::pageInput([]);
        $this->assertSame(0, $input['limit']);
        $this->assertSame(1, $input['page']);
        $this->assertStringNotContainsString('LIMIT', $this->productSql([]));
    }

    public function test_a_given_limit_pages_through_the_list(): void
    {
        $this->assertStringContainsString('LIMIT 0,50', $this->productSql(['limit' => 50]));
        $this->assertStringContainsString('LIMIT 50,50', $this->productSql(['limit' => 50, 'page' => 2]));
        $this->assertStringContainsString('LIMIT 2000,1000', $this->productSql(['limit' => '1000', 'page' => '3']));
    }

    public function test_a_page_is_never_bigger_than_the_cap(): void
    {
        $this->assertSame(SqlController::MAX_PAGE_SIZE, SqlController::pageInput(['limit' => 5000])['limit']);
    }

    public function test_bad_values_fall_back_to_the_whole_list_or_page_one(): void
    {
        $this->assertSame(0, SqlController::pageInput(['limit' => -5])['limit']);
        $this->assertSame(0, SqlController::pageInput(['limit' => 'abc'])['limit']);
        $this->assertSame(1, SqlController::pageInput(['limit' => 20, 'page' => 0])['page']);
        $this->assertSame(1, SqlController::pageInput(['limit' => 20, 'page' => -2])['page']);
    }

    public function test_the_total_never_has_a_limit(): void
    {
        $query = (new Product())->list();
        $query->assignKeys(SqlController::pageInput(['select_type' => 'total', 'limit' => 50, 'page' => 2]));
        $sql = (string)$query;
        $this->assertStringContainsString('COUNT(*) AS total', $sql);
        $this->assertStringNotContainsString('LIMIT', $sql);
    }
}
