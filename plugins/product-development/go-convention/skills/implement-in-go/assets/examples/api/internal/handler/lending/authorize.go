package lending

import (
	"context"
	"fmt"
	"uuid"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/reflect/protoreflect"

	"example.com/library/api/internal/authn"
	"example.com/library/gen/lending/v1/lendingv1connect"
	"example.com/library/internal/crosscutting/errors"
	sharedvo "example.com/library/internal/shared/vo"
)

// ErrPolicyMissing は、手続きを足した時に、方針を書き忘れたことを表す。
var ErrPolicyMissing = errors.Define(errors.ErrInternal, "policy_missing", "手続きの方針が無い")

// policy は、手続きを呼べる主体の条件である。
type policy struct{ v string }

// cardholder は、利用者カードを読めた人である。登録しているかは問わない。借りる時の登録は、usecase が変更と同じトランザクションで確かめる。
var cardholder = policy{"cardholder"}

// policies は、手続きごとの方針である。表に無い手続きは拒む。
var policies = map[string]policy{
	lendingv1connect.LendingServiceBorrowItemProcedure:     cardholder, // "/lending.v1.LendingService/BorrowItem"
	lendingv1connect.LendingServiceGetCurrentLoanProcedure: cardholder,
	lendingv1connect.LendingServiceReturnItemProcedure:     cardholder,
	lendingv1connect.LendingServiceListMyItemsProcedure:    cardholder,
}

// CheckPolicies は、サービスの手続きがすべて policies にあるかを確かめる。run が登録の前に呼び、失敗したら起動しない。
func CheckPolicies(service protoreflect.ServiceDescriptor) error {
	methods := service.Methods()
	for i := range methods.Len() {
		procedure := fmt.Sprintf("/%s/%s", service.FullName(), methods.Get(i).Name())
		if _, ok := policies[procedure]; !ok {
			return errors.With(ErrPolicyMissing, "operation", procedure)
		}
	}
	return nil
}

// Authorize は、手続きの方針を表から引き、主体を解決して ctx に載せる。表に無い手続きは拒む。
func Authorize() connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			// 表に無い手続きも、知らない方針も拒む。方針を足す時は、主体がそれを満たすかの確認もここに足す。
			if policies[req.Spec().Procedure] != cardholder {
				return nil, errors.ErrForbidden
			}
			subject, ok := authn.SubjectFromContext(ctx)
			if !ok {
				return nil, errors.ErrUnauthenticated
			}
			id, err := uuid.Parse(subject.InternalID())
			if err != nil {
				return nil, errors.ErrUnauthenticated
			}
			return next(WithActor(ctx, NewActor(sharedvo.NewMemberIDFromUUID(id))), req)
		}
	}
}
