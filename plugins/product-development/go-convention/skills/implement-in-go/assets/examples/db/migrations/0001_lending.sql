CREATE TABLE member (member_id uuid PRIMARY KEY); -- 登録した利用者
CREATE TABLE item (item_id uuid PRIMARY KEY);     -- 蔵書の一冊

CREATE TABLE loan (                  -- 貸した事実
  loan_id   uuid PRIMARY KEY,
  item_id   uuid NOT NULL REFERENCES item,
  member_id uuid NOT NULL REFERENCES member,
  lent_at   timestamptz NOT NULL,
  due_on    date NOT NULL,
  UNIQUE (loan_id, item_id, member_id)
);
CREATE TABLE loan_return (           -- 返した事実
  loan_id     uuid PRIMARY KEY REFERENCES loan,
  returned_at timestamptz NOT NULL
);
CREATE TABLE active_loan (           -- いま貸出中であること。返すと消す
  item_id   uuid CONSTRAINT active_loan_item_id_key PRIMARY KEY, -- 一冊に貸出中は一件
  loan_id   uuid NOT NULL, -- 一つの貸出に一行であることは、主キーと下の外部キーから導かれる
  member_id uuid NOT NULL,
  FOREIGN KEY (loan_id, item_id, member_id) REFERENCES loan (loan_id, item_id, member_id)
);
CREATE INDEX active_loan_member_id_idx ON active_loan (member_id); -- 冊数を数える
