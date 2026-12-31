-- name: ListLoansForTest :many
SELECT * FROM loan ORDER BY loan_id;

-- name: ListItemLentForTest :many
SELECT * FROM item_lent ORDER BY loan_id;

-- name: ListItemReturnedForTest :many
SELECT * FROM item_returned ORDER BY loan_id;

-- name: ListMemberSuspendedForTest :many
SELECT * FROM member_suspended ORDER BY suspension_id;

-- name: ListLateReturnSuspensionsForTest :many
SELECT * FROM late_return_suspension ORDER BY loan_id;

-- name: ListMismatchesForTest :many
-- 表の制約では止まらない食い違いと、記録の上で同時に10冊を超えていた利用者を挙げる。どの操作の後でも、0件でなければならない。
WITH facts AS (
  SELECT l.loan_id, l.member_id, l.status, e.lent_at, e.due_on, r.returned_at, c.suspension_id,
         s.member_id AS suspended_member_id, s.suspended_at
  FROM loan l
  LEFT JOIN item_lent e USING (loan_id)
  LEFT JOIN item_returned r USING (loan_id)
  LEFT JOIN late_return_suspension c USING (loan_id)
  LEFT JOIN member_suspended s USING (suspension_id)
)
SELECT '貸した記録が無い'::text AS mismatch, loan_id AS id FROM facts WHERE lent_at IS NULL
UNION ALL
SELECT '状態と返却の記録が合わない', loan_id FROM facts WHERE (status = 'returned') <> (returned_at IS NOT NULL)
UNION ALL
SELECT '返した時刻が貸した時刻より前である', loan_id FROM facts WHERE returned_at < lent_at
UNION ALL
SELECT '遅れた返却と貸出停止が合わない', loan_id FROM facts
WHERE coalesce((returned_at AT TIME ZONE 'Asia/Tokyo')::date > due_on, false) <> (suspension_id IS NOT NULL)
UNION ALL
SELECT '借りた人でない利用者を貸出停止にした', loan_id FROM facts
WHERE suspension_id IS NOT NULL AND (suspended_member_id <> member_id OR suspended_at <> returned_at)
UNION ALL
SELECT '貸出停止の原因が一つでない', suspension_id FROM member_suspended s
WHERE (SELECT count(*) FROM late_return_suspension c WHERE c.suspension_id = s.suspension_id) <> 1
UNION ALL
SELECT '同時に10冊を超えていた', member_id FROM (
  SELECT member_id, sum(change) OVER (PARTITION BY member_id ORDER BY at, change) AS held -- 同じ時刻なら、返した分を先に引く
  FROM (SELECT member_id, lent_at AS at, 1 AS change FROM facts UNION ALL SELECT member_id, returned_at, -1 FROM facts) moves WHERE at IS NOT NULL
) counted GROUP BY member_id HAVING max(held) > 10;
