<?php

namespace App\Core;

/**
 * Rounding used for every rupee/paise figure on invoices and quotes.
 *
 * It must give exactly the same result as roundTo() in src/utils/money.js,
 * so the total a user sees while typing is the total that gets saved.
 * Both first clean binary noise by keeping 15 significant digits
 * (2.5 * 0.09 is stored as 0.22499999999999998), then round half away
 * from zero, the usual commercial rule.
 */
final class Money
{
    public static function round(float|int|string $n, int $places = 0): float
    {
        $n      = (float)$n;
        $factor = 10 ** $places;
        $scaled = (float)sprintf('%.15g', abs($n) * $factor);
        $r      = floor($scaled + 0.5);
        $result = ($n < 0 ? -$r : $r) / $factor;
        return $result == 0 ? 0.0 : $result;
    }

    public static function round2(float|int|string $n): float
    {
        return self::round($n, 2);
    }
}
