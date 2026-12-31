package lending_test

import (
	"testing"

	"github.com/stretchr/testify/require"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protodesc"
	"google.golang.org/protobuf/types/descriptorpb"

	"example.com/library/api/internal/handler/lending"
)

func TestCheckPolicies(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		methods               []string
		wantErr               error
	}{
		{
			id: "c0a4d1", name: "どの手続きにも方針があれば、起動してよい",
			description: `Given: サービスの手続きは、借りる、今の貸出を見る、返す、一覧を見る
When: 方針の漏れを確かめる
Then: 失敗しない`,
			methods: []string{"BorrowItem", "GetCurrentLoan", "ReturnItem", "ListMyItems"},
		},
		{
			id: "c0a4d2", name: "方針の無い手続きがあれば、起動しない",
			description: `Given: サービスに、方針を書いていない ExtendLoan がある
When: 方針の漏れを確かめる
Then: 失敗する`,
			methods: []string{"BorrowItem", "ExtendLoan"}, wantErr: lending.ErrPolicyMissing,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			service := &descriptorpb.ServiceDescriptorProto{Name: proto.String("LendingService")}
			for _, method := range tt.methods {
				service.Method = append(service.Method, &descriptorpb.MethodDescriptorProto{
					Name: proto.String(method), InputType: proto.String(".lending.v1.Empty"), OutputType: proto.String(".lending.v1.Empty"),
				})
			}
			file, err := protodesc.NewFile(&descriptorpb.FileDescriptorProto{
				Name: proto.String("policy_test.proto"), Syntax: proto.String("proto3"), Package: proto.String("lending.v1"),
				MessageType: []*descriptorpb.DescriptorProto{{Name: proto.String("Empty")}},
				Service:     []*descriptorpb.ServiceDescriptorProto{service},
			}, nil)
			require.NoError(t, err)

			require.ErrorIs(t, lending.CheckPolicies(file.Services().Get(0)), tt.wantErr)
		})
	}
}
