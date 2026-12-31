-- 表の種類：リソースは、出来事と独立に在るもの。イベントは、起きたこと。
-- ロングタームイベントは、始まりと終わりがあり、途中の状態を持つイベントである。
CREATE TABLE member (member_id uuid PRIMARY KEY); -- リソース。登録した利用者
CREATE TABLE item (                  -- リソース。蔵書の一冊
  item_id uuid PRIMARY KEY,
  title   text NOT NULL CHECK (title <> '')
);

CREATE TABLE loan (                  -- ロングタームイベント。一回の貸出。変わるのは status だけである
  loan_id   uuid PRIMARY KEY,
  item_id   uuid NOT NULL REFERENCES item,
  member_id uuid NOT NULL REFERENCES member,
  status    text NOT NULL CHECK (status IN ('on_loan', 'returned'))
);
CREATE UNIQUE INDEX loan_item_id_on_loan_key ON loan (item_id) WHERE status = 'on_loan'; -- 一冊に、貸出中は一件だけ
CREATE INDEX loan_member_id_on_loan_idx ON loan (member_id) WHERE status = 'on_loan';    -- 借りている蔵書を読む

-- 下の四つの表は、追記するだけである。
CREATE TABLE item_lent (             -- イベント。蔵書を貸した
  loan_id uuid PRIMARY KEY REFERENCES loan,
  lent_at timestamptz NOT NULL,
  due_on  date NOT NULL
);
CREATE TABLE item_returned (         -- イベント。蔵書が返された
  loan_id     uuid PRIMARY KEY REFERENCES loan,
  returned_at timestamptz NOT NULL
);
CREATE TABLE member_suspended (      -- イベント。利用者を貸出停止にした
  suspension_id   uuid PRIMARY KEY,
  member_id       uuid NOT NULL REFERENCES member,
  suspended_at    timestamptz NOT NULL,
  suspended_until date NOT NULL      -- 借りられない最後の日
);
CREATE INDEX member_suspended_member_id_idx ON member_suspended (member_id, suspended_until);
CREATE TABLE late_return_suspension ( -- 対応表。遅れた返却と、それが原因の貸出停止をつなぐ
  loan_id       uuid PRIMARY KEY REFERENCES item_returned,
  suspension_id uuid NOT NULL REFERENCES member_suspended
);
