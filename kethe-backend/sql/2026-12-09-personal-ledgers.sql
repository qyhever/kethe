-- 暂停应用写入并备份后，在 MySQL 8 执行。使用遇错停止的客户端。
SET NAMES utf8mb4;

CREATE TABLE ledgers (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    userId INT NOT NULL,
    name VARCHAR(32) NOT NULL,
    systemKey VARCHAR(16) NULL,
    isArchived BOOLEAN NOT NULL DEFAULT FALSE,
    createdAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updatedAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    PRIMARY KEY (id),
    UNIQUE KEY uq_ledgers_user_id (userId, id),
    UNIQUE KEY uq_ledgers_user_name (userId, name),
    UNIQUE KEY uq_ledgers_user_system_key (userId, systemKey),
    CONSTRAINT fk_ledgers_user FOREIGN KEY (userId) REFERENCES users(id),
    CONSTRAINT chk_ledgers_default_active CHECK (systemKey IS NULL OR systemKey <> 'default' OR isArchived = FALSE)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

ALTER TABLE transactions ADD COLUMN ledgerId BIGINT UNSIGNED NULL;

START TRANSACTION;
INSERT INTO ledgers (userId, name, systemKey)
SELECT id, '默认账本', 'default' FROM users;

UPDATE transactions AS t
JOIN ledgers AS l ON l.userId = t.userId AND l.systemKey = 'default'
SET t.ledgerId = l.id, t.updatedAt = t.updatedAt;

SELECT COUNT(*) AS invalidLedgerReferences
FROM transactions AS t
LEFT JOIN ledgers AS l ON l.userId = t.userId AND l.id = t.ledgerId
WHERE l.id IS NULL;
COMMIT;

-- 非空和复合外键校验全部历史记录，包括已软删除的流水。
ALTER TABLE transactions
    MODIFY COLUMN ledgerId BIGINT UNSIGNED NOT NULL,
    ADD KEY idx_transactions_user_ledger_time (userId, ledgerId, deletedAt, transactionTime DESC, id DESC),
    ADD CONSTRAINT fk_transactions_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id);
