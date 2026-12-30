package errors

type Error struct{ v string }

func (e *Error) Error() string { return e.v }

func Define(v string) *Error { return &Error{v} }
