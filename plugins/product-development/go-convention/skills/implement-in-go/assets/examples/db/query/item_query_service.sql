-- name: ListBorrowedItems :many
SELECT l.item_id, i.title, e.due_on
FROM loan l
JOIN item i ON i.item_id = l.item_id
JOIN item_lent e ON e.loan_id = l.loan_id
WHERE l.member_id = $1 AND l.status = 'on_loan'
ORDER BY e.due_on, l.item_id;

-- name: FindCurrentLoan :one
SELECT l.item_id, i.title, l.loan_id
FROM loan l
JOIN item i ON i.item_id = l.item_id
WHERE l.item_id = $1 AND l.status = 'on_loan';
