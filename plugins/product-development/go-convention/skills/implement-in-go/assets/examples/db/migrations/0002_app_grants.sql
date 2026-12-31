-- アプリのロールには、使う操作だけを許す。貸した事実と返した事実は、変えることも消すこともできない。
GRANT SELECT, UPDATE ON member TO library_app; -- UPDATE は、SELECT ... FOR UPDATE に要る
GRANT SELECT ON item TO library_app;
GRANT SELECT, INSERT ON loan, loan_return TO library_app;
GRANT SELECT, INSERT, DELETE ON active_loan TO library_app;
