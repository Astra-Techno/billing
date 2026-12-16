-- Sign-ins now expire after 30 days without use (AUTH_TOKEN_DAYS).
-- Existing sessions had no expiry; give them the same 30 days from now
-- instead of signing everyone out. Safe to run on existing data: it only
-- fills expires_at where it is empty.
UPDATE personal_access_tokens
   SET expires_at = DATE_ADD(NOW(), INTERVAL 30 DAY)
 WHERE expires_at IS NULL;
