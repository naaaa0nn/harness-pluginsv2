package handler_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protodesc"
	"google.golang.org/protobuf/types/descriptorpb"

	"example.com/library/api/internal/lending/loan/handler"
	loanv1 "example.com/library/gen/lending/v1"
)

func TestCheckPolicies(t *testing.T) {
	t.Parallel()
	file, err := protodesc.NewFile(&descriptorpb.FileDescriptorProto{
		Name: proto.String("new.proto"), Syntax: proto.String("proto3"), Package: proto.String("lending.v1"),
		MessageType: []*descriptorpb.DescriptorProto{{Name: proto.String("Empty")}},
		Service: []*descriptorpb.ServiceDescriptorProto{{Name: proto.String("LoanService"), Method: []*descriptorpb.MethodDescriptorProto{
			{Name: proto.String("BorrowBook"), InputType: proto.String(".lending.v1.Empty"), OutputType: proto.String(".lending.v1.Empty")},
			{Name: proto.String("ExtendLoan"), InputType: proto.String(".lending.v1.Empty"), OutputType: proto.String(".lending.v1.Empty")},
		}}},
	}, nil)
	require.NoError(t, err)

	assert.NoError(t, handler.CheckPolicies(loanv1.File_lending_v1_loan_proto.Services().ByName("LoanService")))
	require.ErrorIs(t, handler.CheckPolicies(file.Services().Get(0)), handler.ErrPolicyMissing)
}
