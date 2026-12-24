ALTER TABLE transactions
    ADD COLUMN clientRequestId CHAR(36) NULL,
    ADD UNIQUE KEY uk_transactions_request (userId, ledgerId, clientRequestId);
