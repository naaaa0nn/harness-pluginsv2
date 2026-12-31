-- name: LockMember :one
SELECT member_id FROM member WHERE member_id = $1 FOR UPDATE;

-- name: ListBorrowerHistory :many
-- 罰則と貸出を別の文で読むと、その間に確定した返却で、罰則がまだ無く、延滞がもう無い借り手になり、断るべき人に貸す。
SELECT l.item_id, l.loan_no, l.member_id, l.lent_at, l.due_on, r.returned_at, p.last_day
FROM loan l LEFT JOIN loan_return r USING (item_id, loan_no) LEFT JOIN loan_penalty p USING (item_id, loan_no)
WHERE l.member_id = $1
ORDER BY l.item_id, l.loan_no;
