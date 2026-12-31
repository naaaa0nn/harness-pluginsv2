package domain

import "errors"

// Request は、リポジトリの interfaceに現れなくても、コマンドが次の状態を返すので集約である。
//
//sumtype:decl
type Request interface {
	Cancel() (RequestResult, error)
	request()
}

type RequestResult struct{ Next Request }

type (
	Requested struct{}
	Withdrawn struct{}
)

func (Requested) Cancel() (RequestResult, error) { return RequestResult{Next: Withdrawn{}}, nil }
func (Withdrawn) Cancel() (RequestResult, error) { return RequestResult{}, errors.New("取消済み") }
func (Requested) request()                       {}
func (Withdrawn) request()                       {}
