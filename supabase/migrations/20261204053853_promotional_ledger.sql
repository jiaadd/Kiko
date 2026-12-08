-- Explicit administrative gifts are distinct from StoreKit purchases.
-- No client grants, RPCs, wallet balances or purchase records are changed here.
alter table private.diamond_ledger drop constraint diamond_ledger_kind_check;
alter table private.diamond_ledger add constraint diamond_ledger_kind_check check (kind in ('checkin','reserve','commit','release','purchase','refund','refund_reversal','ai_reserve','ai_commit','ai_release','promotional'));
