-- E-way bill numbers made up by the local simulation (no GSP credentials)
-- are saved with status 'test' instead of 'active'.
-- Safe on existing data: only adds a value to the list; no rows change.
ALTER TABLE eway_bills
    MODIFY `status` ENUM('active','cancelled','expired','test') NOT NULL DEFAULT 'active';
