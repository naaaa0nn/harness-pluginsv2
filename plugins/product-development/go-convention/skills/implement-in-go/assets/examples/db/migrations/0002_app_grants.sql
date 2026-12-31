-- アプリのロールには、使う操作だけを許す。起きたことの記録は、変えることも消すこともできない。
GRANT SELECT, UPDATE ON member TO library_app; -- UPDATE は、利用者の行のロックに要る
GRANT SELECT ON item TO library_app;
GRANT SELECT, INSERT ON loan, item_lent, item_returned, member_suspended, late_return_suspension TO library_app;
GRANT UPDATE (status) ON loan TO library_app;
