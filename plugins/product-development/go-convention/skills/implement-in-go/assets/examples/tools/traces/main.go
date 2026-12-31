// traces は、Quint のモデルに操作列を書き出させ、Go のテストが読む JSON に変換する。
//
// 使い方: traces <モデル.qnt> <出力.json>
// 答えはモデルが決めたものだけを使い、ここでは判断しない。seed を固定するので、同じモデルからは同じ出力になる。
package main

import (
	"context"
	"encoding/json/jsontext"
	"encoding/json/v2"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
)

const (
	seed  = "20261001"
	count = 12 // 書き出す操作列の数
	steps = 14 // 一つの操作列の長さ
)

// trace は、開始時の冊数と、操作の列である。
type trace struct {
	Source string         `json:"source"`
	Start  map[string]int `json:"start"` // 利用者ごとの、調べる蔵書のほかに借りている冊数
	Steps  []step         `json:"steps"`
}

type step struct {
	Op       string            `json:"op"`
	Member   string            `json:"member,omitempty"`
	Item     string            `json:"item"`
	Accepted bool              `json:"accepted"`
	Reason   string            `json:"reason,omitempty"`
	Held     map[string]string `json:"held"` // 操作の後に貸出中の蔵書と、借りている利用者
}

// state は、Quint が書き出す状態のうち、使う部分である。
type state struct {
	Active struct {
		Loans []struct {
			Item   number `json:"item"`
			Member string `json:"member"`
		} `json:"#set"`
	} `json:"active"`
	Last struct {
		Op     string `json:"op"`
		Member string `json:"member"`
		Item   number `json:"item"`
		Reply  struct {
			Tag string `json:"tag"`
		} `json:"reply"`
	} `json:"last"`
	Others struct {
		Pairs [][2]jsontext.Value `json:"#map"`
	} `json:"others"`
}

type number struct {
	Value string `json:"#bigint"`
}

// replies は、モデルの答えの名前から、Go のエラーの理由コードへの対応である。空なら受理である。
var replies = map[string]string{
	"Lent": "", "Returned": "",
	"LoanLimit": "loan_limit", "ItemOnLoan": "item_on_loan", "ItemNotOnLoan": "item_not_on_loan",
}

func main() {
	if err := run(context.Background(), os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "traces:", err)
		os.Exit(1)
	}
}

func run(ctx context.Context, args []string) error {
	if len(args) != 2 {
		return fmt.Errorf("使い方: traces <モデル.qnt> <出力.json>")
	}
	dir, err := os.MkdirTemp("", "traces")
	if err != nil {
		return err
	}
	written, err := export(ctx, args[0], dir)
	if removeErr := os.RemoveAll(dir); err == nil {
		err = removeErr
	}
	if err != nil {
		return err
	}
	out, err := json.Marshal(written, jsontext.WithIndent("  "), json.Deterministic(true))
	if err != nil {
		return err
	}
	return os.WriteFile(args[1], append(out, '\n'), 0o600)
}

// export は、モデルを動かし、書き出された操作列を読む。
func export(ctx context.Context, model, dir string) ([]trace, error) {
	quint := exec.CommandContext(ctx, "quint", "run", model, "--main", "traces", "--init", "initTrace", "--step", "stepTrace",
		"--seed", seed, "--max-samples", "200", "--n-traces", strconv.Itoa(count), "--max-steps", strconv.Itoa(steps),
		"--no-invariant", "--out-itf", filepath.Join(dir, "{seq}.json"))
	if out, err := quint.CombinedOutput(); err != nil {
		return nil, fmt.Errorf("quint run: %w\n%s", err, out)
	}
	traces := make([]trace, 0, count)
	for i := range count {
		raw, err := os.ReadFile(filepath.Join(dir, strconv.Itoa(i)+".json"))
		if err != nil {
			return nil, err
		}
		var run struct {
			States []state `json:"states"`
		}
		if err := json.Unmarshal(raw, &run); err != nil {
			return nil, err
		}
		converted, err := convert(run.States)
		if err != nil {
			return nil, err
		}
		converted.Source = fmt.Sprintf("%s seed %s の %d 本目", strings.TrimSuffix(filepath.Base(model), ".qnt"), seed, i+1)
		traces = append(traces, converted)
	}
	return traces, nil
}

func convert(states []state) (trace, error) {
	if len(states) < 2 {
		return trace{}, fmt.Errorf("操作の無い操作列がある")
	}
	t := trace{Start: map[string]int{}}
	for _, pair := range states[0].Others.Pairs {
		var member string
		var held number
		if err := json.Unmarshal(pair[0], &member); err != nil {
			return trace{}, err
		}
		if err := json.Unmarshal(pair[1], &held); err != nil {
			return trace{}, err
		}
		n, err := strconv.Atoi(held.Value)
		if err != nil {
			return trace{}, err
		}
		t.Start[member] = n
	}
	for _, s := range states[1:] {
		reason, ok := replies[s.Last.Reply.Tag]
		if !ok {
			return trace{}, fmt.Errorf("知らない答え %q", s.Last.Reply.Tag)
		}
		held := map[string]string{}
		for _, loan := range s.Active.Loans {
			held[loan.Item.Value] = loan.Member
		}
		t.Steps = append(t.Steps, step{Op: s.Last.Op, Member: s.Last.Member, Item: s.Last.Item.Value, Accepted: reason == "", Reason: reason, Held: held})
	}
	return t, nil
}
