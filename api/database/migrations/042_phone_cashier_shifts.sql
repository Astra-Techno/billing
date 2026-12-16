-- Cashier shifts from the phone app. A phone isn't a paired Counter PC, so
-- its shifts have no counter or device: counter_id and device_id become
-- optional and `source` says where the shift was opened. Existing rows stay
-- 'counter'. Safe to run again: a repeated ADD COLUMN or ADD INDEX is skipped.
ALTER TABLE cashier_shifts MODIFY counter_id BIGINT UNSIGNED NULL;
ALTER TABLE cashier_shifts MODIFY device_id BIGINT UNSIGNED NULL;
ALTER TABLE cashier_shifts ADD COLUMN source ENUM('counter','phone') NOT NULL DEFAULT 'counter' AFTER device_id;
ALTER TABLE cashier_shifts ADD INDEX cashier_shift_phone_index (business_id,cashier_user_id,source,status);
