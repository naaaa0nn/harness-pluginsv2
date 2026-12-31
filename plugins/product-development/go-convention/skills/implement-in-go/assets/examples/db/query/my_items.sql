-- name: ListBorrowedItems :many
SELECT l.item_id, l.due_on
FROM loan l
WHERE l.member_id = $1 AND NOT EXISTS (SELECT 1 FROM loan_return r WHERE (r.item_id, r.loan_no) = (l.item_id, l.loan_no))
ORDER BY l.due_on, l.item_id;
