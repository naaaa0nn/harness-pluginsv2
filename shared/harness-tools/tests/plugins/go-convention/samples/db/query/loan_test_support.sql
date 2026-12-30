-- db/query/loan_test_support.sql。本番と別の生成の package（testsqlcgen）へ生成する。
-- name: ListLoansForTest :many
SELECT * FROM loan ORDER BY loan_id;

-- active_loan と loan_return も同じ形にする。

-- name: ListActiveLoansForTest :many
SELECT * FROM active_loan ORDER BY loan_id;

-- name: ListLoanReturnsForTest :many
SELECT * FROM loan_return ORDER BY loan_id;
