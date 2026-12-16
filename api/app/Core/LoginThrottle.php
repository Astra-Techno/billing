<?php

namespace App\Core;

/**
 * Slows down password guessing on the sign-in form.
 *
 * Failed attempts are counted per email + IP address and per IP address,
 * inside a rolling window. Once either count reaches its limit, sign-in for
 * that email/IP is refused until the oldest failure falls out of the window.
 * A successful sign-in clears the email + IP count.
 */
class LoginThrottle
{
    public const WINDOW_SECONDS   = 900;  // 15 minutes
    public const MAX_PER_ACCOUNT  = 5;    // per email + IP
    public const MAX_PER_IP       = 30;   // per IP, across all emails

    /** Seconds the caller must wait, or 0 when sign-in may be tried. */
    public static function retryAfter(string $email, string $ip, ?int $now = null): int
    {
        $now = $now ?? time();
        $wait = 0;
        foreach (self::buckets($email, $ip) as $key => $max) {
            $hits = self::hits($key, $now);
            if (count($hits) >= $max) {
                $wait = max($wait, $hits[count($hits) - $max] + self::WINDOW_SECONDS - $now);
            }
        }
        return max(0, $wait);
    }

    public static function recordFailure(string $email, string $ip, ?int $now = null): void
    {
        $now = $now ?? time();
        foreach (array_keys(self::buckets($email, $ip)) as $key) {
            $hits   = self::hits($key, $now);
            $hits[] = $now;
            Cache::put($key, array_slice($hits, -self::MAX_PER_IP), self::WINDOW_SECONDS);
        }
    }

    public static function clear(string $email, string $ip): void
    {
        Cache::forget(self::accountKey($email, $ip));
    }

    /** @return array<string,int> cache key => limit */
    private static function buckets(string $email, string $ip): array
    {
        return [
            self::accountKey($email, $ip) => self::MAX_PER_ACCOUNT,
            'login_ip_' . hash('sha256', $ip) => self::MAX_PER_IP,
        ];
    }

    private static function accountKey(string $email, string $ip): string
    {
        return 'login_acct_' . hash('sha256', strtolower(trim($email)) . '|' . $ip);
    }

    /** Failure times still inside the window, oldest first. */
    private static function hits(string $key, int $now): array
    {
        $hits = Cache::get($key, []);
        if (!is_array($hits)) return [];
        $hits = array_values(array_filter($hits, fn($t) => is_int($t) && $t > $now - self::WINDOW_SECONDS));
        sort($hits);
        return $hits;
    }
}
