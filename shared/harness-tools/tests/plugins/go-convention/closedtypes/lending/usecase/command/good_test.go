package command

import (
	"testing"

	domain "example.com/library/lending/domain/loan"
)

func TestReturn(t *testing.T) {
	var l domain.Loan = domain.OnLoan{}
	if _, err := l.Return(); err != nil {
		t.Fatal(err)
	}
	if l.Status() != domain.StatusOnLoan {
		t.Fatal(l)
	}
}
