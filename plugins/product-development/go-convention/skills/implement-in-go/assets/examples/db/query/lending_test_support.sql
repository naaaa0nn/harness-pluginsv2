-- name: ListLoansForTest :many
SELECT * FROM loan ORDER BY item_id, loan_no;

-- name: ListLoanReturnsForTest :many
SELECT * FROM loan_return ORDER BY item_id, loan_no;

-- name: ListLoanPenaltiesForTest :many
SELECT * FROM loan_penalty ORDER BY item_id, loan_no;

-- name: ListOpenLoansForTest :many
SELECT l.* FROM loan l WHERE NOT EXISTS (SELECT 1 FROM loan_return r WHERE (r.item_id, r.loan_no) = (l.item_id, l.loan_no)) ORDER BY l.item_id, l.loan_no;
