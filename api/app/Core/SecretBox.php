<?php

namespace App\Core;

/**
 * Encrypts small secrets (like a business's e-way bill portal password)
 * before they are stored. Uses AES-256-GCM with a key from the
 * SECRETS_KEY environment value (32 bytes, base64).
 *
 * Values written before this existed are plain text; open() returns them
 * unchanged so nothing breaks, and they are encrypted on the next save.
 */
class SecretBox
{
    private const PREFIX = 'enc:v1:';

    public static function hasKey(): bool
    {
        return self::key() !== null;
    }

    public static function seal(?string $plain): ?string
    {
        if ($plain === null || $plain === '') return $plain;
        $key = self::key();
        if ($key === null) {
            error_log('[billing] SECRETS_KEY is not set; a secret was stored without encryption.');
            return $plain;
        }
        $iv     = random_bytes(12);
        $tag    = '';
        $cipher = openssl_encrypt($plain, 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $iv, $tag);
        if ($cipher === false) throw new \RuntimeException('Could not encrypt secret.');
        return self::PREFIX . base64_encode($iv . $tag . $cipher);
    }

    public static function open(?string $stored): ?string
    {
        if ($stored === null || $stored === '' || !str_starts_with($stored, self::PREFIX)) return $stored;
        $key = self::key();
        if ($key === null) throw new \RuntimeException('SECRETS_KEY is not set, so a stored secret cannot be read.');
        $raw = base64_decode(substr($stored, strlen(self::PREFIX)), true);
        if ($raw === false || strlen($raw) < 29) throw new \RuntimeException('Stored secret is damaged.');
        $plain = openssl_decrypt(substr($raw, 28), 'aes-256-gcm', $key, OPENSSL_RAW_DATA, substr($raw, 0, 12), substr($raw, 12, 16));
        if ($plain === false) throw new \RuntimeException('Stored secret could not be decrypted (wrong SECRETS_KEY?).');
        return $plain;
    }

    private static function key(): ?string
    {
        $value = $_ENV['SECRETS_KEY'] ?? getenv('SECRETS_KEY') ?: '';
        if ($value === '') return null;
        $key = base64_decode($value, true);
        if ($key === false || strlen($key) !== 32)
            throw new \RuntimeException('SECRETS_KEY must be 32 random bytes, base64 encoded.');
        return $key;
    }
}
