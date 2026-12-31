-- アプリのロールには、使う操作だけを許す。起きたことの記録は、変えることも消すこともできない。
GRANT SELECT, UPDATE ON member TO library_app; -- UPDATE は、SELECT ... FOR UPDATE に要る
GRANT SELECT ON item TO library_app;
GRANT SELECT, INSERT ON loan, loan_return, loan_penalty TO library_app;
