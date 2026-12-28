CREATE TABLE users (user_id uuid PRIMARY KEY);

CREATE TABLE loan (                  -- 貸した事実
  loan_id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users,
  book_id uuid NOT NULL,
  lent_at timestamptz NOT NULL,
  due_on  date NOT NULL,
  UNIQUE (loan_id, book_id, user_id)
);
CREATE TABLE loan_overdue (          -- 延滞になった事実
  loan_id    uuid PRIMARY KEY REFERENCES loan,
  overdue_at timestamptz NOT NULL
);
CREATE TABLE loan_return (           -- 返した事実
  loan_id     uuid PRIMARY KEY REFERENCES loan,
  returned_at timestamptz NOT NULL
);
CREATE TABLE active_loan (           -- いま貸出中であること。返却で消す
  loan_id uuid PRIMARY KEY,
  book_id uuid NOT NULL CONSTRAINT active_loan_book_id_key UNIQUE, -- 一冊に貸出中は一件
  user_id uuid NOT NULL,
  version bigint NOT NULL,           -- 状態が変わるたびに一つ進む
  FOREIGN KEY (loan_id, book_id, user_id) REFERENCES loan (loan_id, book_id, user_id)
);
