<?php

namespace Tests\Unit;

use App\Core\Money;
use PHPUnit\Framework\TestCase;

/** The same cases are checked against src/utils/money.js by Vitest. */
class MoneyTest extends TestCase
{
    public static function cases(): array
    {
        $rows = json_decode(file_get_contents(__DIR__ . '/../fixtures/rounding-cases.json'), true);
        $out = [];
        foreach ($rows as $r) $out[$r['why']] = [$r['value'], $r['places'], $r['expected']];
        return $out;
    }

    /** @dataProvider cases */
    #[\PHPUnit\Framework\Attributes\DataProvider('cases')]
    public function test_rounding_matches_shared_cases(float $value, int $places, float $expected): void
    {
        $this->assertSame($expected, Money::round($value, $places));
    }

    public function test_cgst_on_two_fifty_at_eighteen_percent_is_23_paise(): void
    {
        $this->assertSame(0.23, Money::round2(2.5 * 9 / 100));
    }
}
