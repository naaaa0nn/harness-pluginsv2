CREATE TABLE member (member_id uuid PRIMARY KEY); -- 登録した利用者
CREATE TABLE item (item_id uuid PRIMARY KEY);     -- 蔵書の一冊

-- 下の三つの表は、起きたことを追記するだけである。いまの状態は、ここから復元する。
CREATE TABLE loan (                  -- 貸したこと
  item_id   uuid NOT NULL REFERENCES item,
  loan_no   integer NOT NULL CHECK (loan_no > 0), -- その蔵書の何回目の貸出か
  member_id uuid NOT NULL REFERENCES member,
  lent_at   timestamptz NOT NULL,
  due_on    date NOT NULL,
  prev_loan_no integer GENERATED ALWAYS AS (NULLIF(loan_no - 1, 0)) STORED, -- 一つ前の貸出。一回目は無い
  CONSTRAINT loan_pkey PRIMARY KEY (item_id, loan_no) -- 同じ履歴を読んだ二人のうち、一人だけに貸す
);
CREATE INDEX loan_member_id_idx ON loan (member_id); -- 借り手の履歴を読む
CREATE TABLE loan_return (           -- 返したこと
  item_id     uuid,
  loan_no     integer,
  returned_at timestamptz NOT NULL,
  CONSTRAINT loan_return_pkey PRIMARY KEY (item_id, loan_no), -- 一つの貸出を返すのは一度だけ
  FOREIGN KEY (item_id, loan_no) REFERENCES loan
);
-- 一つ前の貸出が返っていなければ、次の貸出は入らない。番号の抜けも入らない。
ALTER TABLE loan ADD CONSTRAINT loan_prev_returned_fkey FOREIGN KEY (item_id, prev_loan_no) REFERENCES loan_return;
CREATE TABLE loan_penalty (          -- 遅れて返したことで決まった罰則。遅れた時だけ行がある
  item_id  uuid,
  loan_no  integer,
  last_day date NOT NULL,
  PRIMARY KEY (item_id, loan_no),
  FOREIGN KEY (item_id, loan_no) REFERENCES loan_return
);
