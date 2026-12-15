-- Existing ledgers were initialized with standard categories.
ALTER TABLE ledgers ADD COLUMN templateId VARCHAR(16) NOT NULL DEFAULT 'standard' AFTER systemKey;
