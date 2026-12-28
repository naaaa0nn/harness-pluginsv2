// Package shelf は、集約の外の封じた値と、protobuf の oneof の生成型の見本である。
package shelf

type Kind struct{ v string }

var (
	KindOpen   = Kind{"open"}
	KindClosed = Kind{"closed"}
)

type Request struct{ Place isRequest_Place }

func (r *Request) GetPlace() isRequest_Place { return r.Place }

//sumtype:decl
type isRequest_Place interface{ isRequest_Place() }

type Request_Room struct{ Room string }

func (*Request_Room) isRequest_Place() {}
