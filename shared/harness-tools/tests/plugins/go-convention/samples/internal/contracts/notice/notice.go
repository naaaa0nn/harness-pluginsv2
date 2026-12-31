// Package notice は、延滞の通知の要求を表す。
package notice

import "example.com/library/internal/crosscutting/errors"

var ErrEmptyRequestID = errors.Define(errors.ErrInvalidInput, "notice_request_id_empty", "通知の要求の ID が空")

type RequestID struct{ v string }

func NewRequestID(s string) (RequestID, error) {
	if s == "" {
		return RequestID{}, ErrEmptyRequestID
	}
	return RequestID{s}, nil
}

func (i RequestID) Value() string { return i.v }

type RelayID struct{ v string }

func NewRelayID(s string) RelayID { return RelayID{s} }

type BatchSize struct{ n int }

func NewBatchSize(n int) BatchSize { return BatchSize{n} }

type Notice struct{ body string }

func NewNotice(body string) Notice { return Notice{body} }
func (n Notice) Body() string      { return n.body }

type ClaimCandidate struct{ id RequestID }

func NewClaimCandidate(id RequestID) ClaimCandidate { return ClaimCandidate{id} }
func (c ClaimCandidate) RequestID() RequestID       { return c.id }

type Claim struct {
	id     RequestID
	notice Notice
}

func NewClaim(id RequestID, notice Notice) Claim { return Claim{id, notice} }
func (c Claim) RequestID() RequestID             { return c.id }
func (c Claim) Notice() Notice                   { return c.notice }
