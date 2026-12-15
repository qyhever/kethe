-- Apply after 2026-12-09-personal-ledgers.sql with application writes paused.

-- Back up the database first. MySQL DDL commits implicitly. If any step fails,

-- keep writes paused and restore the backup before rerunning the full upgrade.

ALTER TABLE categories
  ADD COLUMN ledgerId BIGINT UNSIGNED NULL,
  ADD COLUMN legacySettingId BIGINT UNSIGNED NULL,
  ADD UNIQUE KEY uq_categories_migration (ledgerId, legacySettingId),
  ADD UNIQUE KEY uq_categories_ledger_id (userId, ledgerId, id),
  DROP INDEX uk_categories_user_system_key,
  ADD UNIQUE KEY uk_categories_ledger_system (ledgerId, systemKey);

ALTER TABLE members
  ADD COLUMN ledgerId BIGINT UNSIGNED NULL,
  ADD COLUMN legacySettingId BIGINT UNSIGNED NULL,
  ADD UNIQUE KEY uq_members_migration (ledgerId, legacySettingId),
  ADD UNIQUE KEY uq_members_ledger_id (userId, ledgerId, id),
  DROP INDEX uk_members_user_system,
  ADD UNIQUE KEY uk_members_ledger_system (ledgerId, systemKey);

ALTER TABLE expense_projects
  ADD COLUMN ledgerId BIGINT UNSIGNED NULL,
  ADD COLUMN legacySettingId BIGINT UNSIGNED NULL,
  ADD UNIQUE KEY uq_expense_projects_migration (ledgerId, legacySettingId),
  ADD UNIQUE KEY uq_expense_projects_ledger_id (userId, ledgerId, id);

ALTER TABLE merchants
  ADD COLUMN ledgerId BIGINT UNSIGNED NULL,
  ADD COLUMN legacySettingId BIGINT UNSIGNED NULL,
  ADD UNIQUE KEY uq_merchants_migration (ledgerId, legacySettingId),
  ADD UNIQUE KEY uq_merchants_ledger_id (userId, ledgerId, id),
  DROP INDEX uk_merchants_user_system,
  ADD UNIQUE KEY uk_merchants_ledger_system (ledgerId, systemKey);

CREATE TEMPORARY TABLE ledger_settings_migration_check (
  valid TINYINT NOT NULL CHECK (valid = 1)
);
START TRANSACTION;

UPDATE categories s JOIN ledgers l ON l.userId = s.userId AND l.systemKey = 'default'
SET s.ledgerId = l.id, s.updatedAt = s.updatedAt;

INSERT INTO categories (userId, ledgerId, legacySettingId, categoryType, parentId, name, remark, iconId, systemKey, isSystemDefault, sortOrder, isEnabled, deletedAt, createdAt, updatedAt)
SELECT s.userId, l.id, s.id, s.categoryType, s.parentId, s.name, s.remark, s.iconId, s.systemKey, s.isSystemDefault, s.sortOrder, s.isEnabled, s.deletedAt, s.createdAt, s.updatedAt
FROM categories s
JOIN ledgers d ON d.id = s.ledgerId AND d.systemKey = 'default'
JOIN ledgers l ON l.userId = s.userId AND l.id <> d.id;


UPDATE categories c
JOIN categories p ON p.ledgerId = c.ledgerId AND p.legacySettingId = c.parentId
SET c.parentId = p.id, c.updatedAt = c.updatedAt
WHERE c.legacySettingId IS NOT NULL;


UPDATE transactions t
JOIN categories s ON s.ledgerId = t.ledgerId AND s.legacySettingId = t.categoryId
SET t.categoryId = s.id, t.updatedAt = t.updatedAt;


UPDATE members s JOIN ledgers l ON l.userId = s.userId AND l.systemKey = 'default'
SET s.ledgerId = l.id, s.updatedAt = s.updatedAt;

INSERT INTO members (userId, ledgerId, legacySettingId, name, iconKey, systemKey, isSystemDefault, sortOrder, deletedAt, createdAt, updatedAt)
SELECT s.userId, l.id, s.id, s.name, s.iconKey, s.systemKey, s.isSystemDefault, s.sortOrder, s.deletedAt, s.createdAt, s.updatedAt
FROM members s
JOIN ledgers d ON d.id = s.ledgerId AND d.systemKey = 'default'
JOIN ledgers l ON l.userId = s.userId AND l.id <> d.id;


UPDATE transactions t
JOIN members s ON s.ledgerId = t.ledgerId AND s.legacySettingId = t.memberId
SET t.memberId = s.id, t.updatedAt = t.updatedAt;


UPDATE expense_projects s JOIN ledgers l ON l.userId = s.userId AND l.systemKey = 'default'
SET s.ledgerId = l.id, s.updatedAt = s.updatedAt;

INSERT INTO expense_projects (userId, ledgerId, legacySettingId, name, iconKey, startDate, endDate, remark, isArchived, deletedAt, createdAt, updatedAt)
SELECT s.userId, l.id, s.id, s.name, s.iconKey, s.startDate, s.endDate, s.remark, s.isArchived, s.deletedAt, s.createdAt, s.updatedAt
FROM expense_projects s
JOIN ledgers d ON d.id = s.ledgerId AND d.systemKey = 'default'
JOIN ledgers l ON l.userId = s.userId AND l.id <> d.id;


UPDATE transactions t
JOIN expense_projects s ON s.ledgerId = t.ledgerId AND s.legacySettingId = t.expenseProjectId
SET t.expenseProjectId = s.id, t.updatedAt = t.updatedAt;


UPDATE merchants s JOIN ledgers l ON l.userId = s.userId AND l.systemKey = 'default'
SET s.ledgerId = l.id, s.updatedAt = s.updatedAt;

INSERT INTO merchants (userId, ledgerId, legacySettingId, name, iconKey, systemKey, isSystemDefault, sortOrder, createdAt, updatedAt)
SELECT s.userId, l.id, s.id, s.name, s.iconKey, s.systemKey, s.isSystemDefault, s.sortOrder, s.createdAt, s.updatedAt
FROM merchants s
JOIN ledgers d ON d.id = s.ledgerId AND d.systemKey = 'default'
JOIN ledgers l ON l.userId = s.userId AND l.id <> d.id;


UPDATE transactions t
JOIN merchants s ON s.ledgerId = t.ledgerId AND s.legacySettingId = t.merchantId
SET t.merchantId = s.id, t.updatedAt = t.updatedAt;


-- Abort on any missing ledger or mismatched reference before committing data.
INSERT INTO ledger_settings_migration_check (valid)
SELECT 0 FROM categories WHERE ledgerId IS NULL
UNION ALL
SELECT 0 FROM transactions t LEFT JOIN categories s
  ON s.userId = t.userId AND s.ledgerId = t.ledgerId AND s.id = t.categoryId
  WHERE t.categoryId IS NOT NULL AND s.id IS NULL
UNION ALL
SELECT 0 FROM members WHERE ledgerId IS NULL
UNION ALL
SELECT 0 FROM transactions t LEFT JOIN members s
  ON s.userId = t.userId AND s.ledgerId = t.ledgerId AND s.id = t.memberId
  WHERE t.memberId IS NOT NULL AND s.id IS NULL
UNION ALL
SELECT 0 FROM expense_projects WHERE ledgerId IS NULL
UNION ALL
SELECT 0 FROM transactions t LEFT JOIN expense_projects s
  ON s.userId = t.userId AND s.ledgerId = t.ledgerId AND s.id = t.expenseProjectId
  WHERE t.expenseProjectId IS NOT NULL AND s.id IS NULL
UNION ALL
SELECT 0 FROM merchants WHERE ledgerId IS NULL
UNION ALL
SELECT 0 FROM transactions t LEFT JOIN merchants s
  ON s.userId = t.userId AND s.ledgerId = t.ledgerId AND s.id = t.merchantId
  WHERE t.merchantId IS NOT NULL AND s.id IS NULL
UNION ALL
SELECT 0 FROM categories c LEFT JOIN categories p
  ON p.userId = c.userId AND p.ledgerId = c.ledgerId AND p.id = c.parentId
  WHERE c.parentId IS NOT NULL AND p.id IS NULL;
COMMIT;
DROP TEMPORARY TABLE ledger_settings_migration_check;

ALTER TABLE categories
  MODIFY COLUMN ledgerId BIGINT UNSIGNED NOT NULL,
  ADD CONSTRAINT fk_categories_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
  DROP INDEX uq_categories_migration,
  DROP COLUMN legacySettingId;

ALTER TABLE members
  MODIFY COLUMN ledgerId BIGINT UNSIGNED NOT NULL,
  ADD CONSTRAINT fk_members_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
  DROP INDEX uq_members_migration,
  DROP COLUMN legacySettingId;

ALTER TABLE expense_projects
  MODIFY COLUMN ledgerId BIGINT UNSIGNED NOT NULL,
  ADD CONSTRAINT fk_expense_projects_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
  DROP INDEX uq_expense_projects_migration,
  DROP COLUMN legacySettingId;

ALTER TABLE merchants
  MODIFY COLUMN ledgerId BIGINT UNSIGNED NOT NULL,
  ADD CONSTRAINT fk_merchants_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
  DROP INDEX uq_merchants_migration,
  DROP COLUMN legacySettingId;

ALTER TABLE categories
  DROP FOREIGN KEY fk_categories_parent,
  ADD CONSTRAINT fk_categories_parent_ledger FOREIGN KEY (userId, ledgerId, parentId)
    REFERENCES categories(userId, ledgerId, id);

ALTER TABLE transactions
  DROP FOREIGN KEY fk_transactions_category,
  ADD CONSTRAINT fk_transactions_category_ledger FOREIGN KEY (userId, ledgerId, categoryId)
    REFERENCES categories(userId, ledgerId, id);

ALTER TABLE transactions
  DROP FOREIGN KEY fk_transactions_member,
  ADD CONSTRAINT fk_transactions_member_ledger FOREIGN KEY (userId, ledgerId, memberId)
    REFERENCES members(userId, ledgerId, id);

ALTER TABLE transactions
  DROP FOREIGN KEY fk_transactions_expense_project,
  ADD CONSTRAINT fk_transactions_expense_project_ledger FOREIGN KEY (userId, ledgerId, expenseProjectId)
    REFERENCES expense_projects(userId, ledgerId, id);

ALTER TABLE transactions
  DROP FOREIGN KEY fk_transactions_merchant,
  ADD CONSTRAINT fk_transactions_merchant_ledger FOREIGN KEY (userId, ledgerId, merchantId)
    REFERENCES merchants(userId, ledgerId, id);
