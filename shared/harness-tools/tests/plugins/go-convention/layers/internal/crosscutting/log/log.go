package log

import "example.com/library/internal/crosscutting/internal/txcontext" // 指摘: log は、この txcontext を import しない

var _ txcontext.Tx

type Operation struct{ Name string }
