-- Create super admin user if not already exists.
-- No password is stored here: the account starts locked ('!' never matches a
-- password hash). Set SUPER_ADMIN_PASSWORD in api/.env and run deploy.php
-- once; it sets the password only while the account is still locked.
INSERT INTO users (name, email, mobile, password, is_super_admin, active, created_at, updated_at)
SELECT 'Super Admin', 'admin@aibilling.com', '', '!', 1, 1, NOW(), NOW()
WHERE NOT EXISTS (
  SELECT 1 FROM users WHERE email = 'admin@aibilling.com'
);
