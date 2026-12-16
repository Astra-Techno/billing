<?php

namespace App\Core;

class Auth
{
    private static ?object $user       = null;
    private static ?int    $businessId = null;
    private static ?int    $deviceId = null;
    private static ?int    $counterId = null;
    private static ?int    $counterLocationId = null;

    public static function user(): ?object
    {
        return self::$user;
    }

    public static function setUser(?object $user): void
    {
        self::$user = $user;
    }

    public static function check(): bool
    {
        return self::$user !== null;
    }

    public static function id(): ?int
    {
        return self::$user?->id ?? null;
    }

    // ── Business context (multi-tenant) ───────────────────────────────────────

    public static function businessId(): ?int
    {
        return self::$businessId;
    }

    public static function setBusinessId(?int $id): void
    {
        self::$businessId = $id;
    }

    public static function setDeviceContext(?int $deviceId, ?int $counterId, ?int $locationId): void
    {
        self::$deviceId = $deviceId;
        self::$counterId = $counterId;
        self::$counterLocationId = $locationId;
    }

    public static function deviceId(): ?int { return self::$deviceId; }
    public static function counterId(): ?int { return self::$counterId; }
    public static function counterLocationId(): ?int { return self::$counterLocationId; }

    // ── Location-based access control ──────────────────────────────────────

    /**
     * Get the location IDs the current user is restricted to.
     * Returns empty array if no restriction (owner/admin or no assignment).
     * Used by Query builder for {user_location_ids} placeholder.
     */
    public static function locationIds(): array
    {
        $user = self::$user;
        if (!$user) return [];

        $role = $user->business_role ?? null;
        if (in_array($role, ['owner', 'admin'], true)) return [];

        $businessId = self::$businessId;
        if (!$businessId) return [];

        $row = DB::selectOne(
            "SELECT location_ids FROM business_users WHERE business_id = ? AND user_id = ? AND active = 1 LIMIT 1",
            [$businessId, $user->id]
        );

        return $row && $row->location_ids ? json_decode($row->location_ids, true) : [];
    }

    // ── Token management ──────────────────────────────────────────────────────

    public static function validateToken(string $plainToken): ?object
    {
        $hash = hash('sha256', $plainToken);

        return DB::selectOne(
            "SELECT * FROM personal_access_tokens
             WHERE token = ?
               AND (expires_at IS NULL OR expires_at > NOW())
             LIMIT 1",
            [$hash]
        ) ?: null;
    }

    public static function createToken(int $userId, string $name = 'auth-token', ?int $businessId = null): string
    {
        $plain = bin2hex(random_bytes(40));
        $hash  = hash('sha256', $plain);

        DB::statement(
            "INSERT INTO personal_access_tokens
                (tokenable_type, tokenable_id, business_id, name, token, expires_at, created_at, updated_at)
             VALUES (?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? DAY), NOW(), NOW())",
            ['App\\Tables\\User', $userId, $businessId, $name, $hash, self::tokenLifetimeDays()]
        );

        return $plain;
    }

    /**
     * A readable name for a sign-in, such as "Samsung SM-A155F" from the
     * phone app. Anything missing or unusable becomes "web".
     */
    public static function deviceName(mixed $raw): string
    {
        if (!is_string($raw)) return 'web';
        $name = preg_replace('/[\x00-\x1F\x7F]+/u', ' ', $raw) ?? '';
        $name = trim(preg_replace('/\s+/u', ' ', $name) ?? '');
        if ($name === '') return 'web';
        return mb_substr($name, 0, 60);
    }

    /** Name of the sign-in that made this request, or "web". */
    public static function currentTokenName(): string
    {
        $token = RequestHolder::bearerToken();
        if (!$token) return 'web';
        $row = DB::selectOne('SELECT name FROM personal_access_tokens WHERE token = ? LIMIT 1', [hash('sha256', $token)]);
        return $row && $row->name !== '' ? (string)$row->name : 'web';
    }

    public static function updateTokenLastUsed(string $plainToken, ?string $lastUsedAt = null): void
    {
        if ($lastUsedAt) {
            $ts = strtotime($lastUsedAt);
            if ($ts && $ts > time() - 300) {
                return;
            }
        }

        $hash = hash('sha256', $plainToken);
        // Sliding expiry: a session that keeps being used stays signed in,
        // one left unused for the lifetime runs out.
        DB::statement(
            "UPDATE personal_access_tokens
                SET last_used_at = NOW(), expires_at = DATE_ADD(NOW(), INTERVAL ? DAY)
              WHERE token = ?",
            [self::tokenLifetimeDays(), $hash]
        );
    }

    public static function deleteCurrentToken(): void
    {
        $token = RequestHolder::bearerToken();
        if (!$token) return;

        $hash = hash('sha256', $token);
        DB::statement("DELETE FROM personal_access_tokens WHERE token = ?", [$hash]);
    }

    /** Days a sign-in stays valid without use (AUTH_TOKEN_DAYS, default 30). */
    public static function tokenLifetimeDays(): int
    {
        $days = (int)($_ENV['AUTH_TOKEN_DAYS'] ?? 30);
        return max(1, min($days, 365));
    }

    /** Sign out every other session of this user, keeping the current one. */
    public static function deleteOtherTokens(int $userId): void
    {
        $current = RequestHolder::bearerToken();
        DB::statement(
            "DELETE FROM personal_access_tokens
              WHERE tokenable_type = ? AND tokenable_id = ? AND token <> ?",
            ['App\\Tables\\User', $userId, $current ? hash('sha256', $current) : '']
        );
    }

    public static function deleteAllTokens(int $userId): void
    {
        DB::statement(
            "DELETE FROM personal_access_tokens WHERE tokenable_type = ? AND tokenable_id = ?",
            ['App\\Tables\\User', $userId]
        );
    }
}
