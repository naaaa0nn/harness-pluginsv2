-- name: ListLoansForTest :many
SELECT * FROM loan ORDER BY loan_id;

-- name: ListActiveLoansForTest :many
SELECT * FROM active_loan ORDER BY item_id;

-- name: ListLoanReturnsForTest :many
SELECT * FROM loan_return ORDER BY loan_id;
