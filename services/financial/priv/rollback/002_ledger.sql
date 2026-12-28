DROP TABLE ledger_entries, ledger_transactions;
DROP FUNCTION ledger_immutable(), ledger_same_transaction(), ledger_balanced();
DELETE FROM schema_migrations WHERE version = '002_ledger.sql';
