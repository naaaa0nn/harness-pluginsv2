package domain

import "errors"

type Hold interface { // 指摘: Hold が、封じられていない
	Cancel() error
}

type Waiting struct{ status string }

type Kept struct{ status string }

func (h *Waiting) Cancel() error { // 指摘: Waiting のメソッドが、ポインタで受けている
	h.status = "cancelled" // 指摘: 元の値を持つ側からも変わって見える
	return nil
}

func (Kept) Cancel() error { return errors.New("取り置き済み") }

//sumtype:decl
type Fine interface{ sealedFine() }

type Unpaid struct{ paid bool }

func (f *Unpaid) sealedFine() {} // 指摘: Unpaid のメソッドが、ポインタで受けている
func (f *Unpaid) Pay() { // 指摘: Unpaid のメソッドが、ポインタで受けている
	f.paid = true // 指摘: 元の値を持つ側からも変わって見える
}

// Counter は、満たす型が一つしか無い。
type Counter interface{ Add() }

type Shelf struct{ n int }

func (s *Shelf) Add() { s.n++ }
