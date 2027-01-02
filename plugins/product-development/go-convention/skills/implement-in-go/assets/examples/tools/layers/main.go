// layers は、package の置き場から、import してよい相手を確かめる。
//
// 止めるのは、おもに次の三つである。
//   - 境界づけられたコンテキストが、別のコンテキストのコードを使う。
//   - 一つの集約だけを扱う置き場のファイルが、二つ以上の集約を使う。
//   - 内側の層が、外側の層を知る。
//
// 表は allowed-imports.md に、置き場の読み取り方は package-layout.md の構成に合わせてある。別の構成で使うなら、allowed と locate を直す。横断の package を足すなら、crosscutting にも足す。
// 置き場を読み取れない package は、違反として出す。読み取り方が構成と合わないまま、何も検査せずに通さないためである。
// _test.go と tools の下は見ない。生成したコードは、置き場だけを見る。
package main

import (
	"go/ast"
	"slices"
	"strconv"
	"strings"

	"golang.org/x/tools/go/analysis"
	"golang.org/x/tools/go/analysis/singlechecker"
)

func main() { singlechecker.Main(analyzer) }

var analyzer = &analysis.Analyzer{
	Name: "layers",
	Doc:  "package の置き場から、import してよい相手を確かめる",
	Run:  run,
}

// place は、package の置き場である。
type place struct {
	layer     string // 表の置き場。読み取れなければ空
	context   string // 境界づけられたコンテキストの名前。例: lending。横断の置き場では空
	aggregate string // 集約の名前。例: item
}

// allowed は、置き場ごとに import してよい相手である。
// コンテキストの中の置き場は、同じコンテキストの相手に限る。"自分の " は、さらに同じ集約に限る。
var allowed = map[string][]string{
	"domain/vo":             {"shared/vo", "errors"},
	"domain/集約/vo":          {"domain/vo", "shared/vo", "errors"},
	"domain/event":          {"domain/vo", "shared/vo", "errors"},
	"domain/集約":             {"自分の domain/集約/vo", "domain/event", "domain/vo", "shared/vo", "errors"},
	"usecase/command":       {"domain/集約", "domain/集約/vo", "domain/vo", "tx", "shared/vo", "errors", "clock", "idgen"},
	"usecase/orchestration": {"domain/集約", "domain/集約/vo", "domain/vo", "tx", "shared/vo", "errors", "clock", "idgen"},
	"usecase/procedure":     {"domain/集約/vo", "domain/vo", "tx", "shared/vo", "errors", "failure", "clock", "idgen", "log", "contracts"},
	"usecase/query":         {"domain/集約/vo", "domain/vo", "tx", "shared/vo", "errors"},
	"repository":            {"domain/集約", "domain/event", "domain/集約/vo", "domain/vo", "usecase/procedure", "repository/marshaller", "repository/sqlcgen", "rdb", "clock", "idgen", "shared/vo", "errors", "contracts"},
	"repository/marshaller": {"domain/集約", "domain/event", "domain/集約/vo", "domain/vo", "usecase/procedure", "repository/sqlcgen", "rdb", "shared/vo", "errors", "contracts"},
	"query":                 {"usecase/query", "domain/集約/vo", "domain/vo", "query/sqlcgen", "rdb", "shared/vo", "errors", "failure", "log"},
	"external":              {"usecase/command", "usecase/orchestration", "usecase/procedure", "domain/集約/vo", "domain/vo", "shared/vo", "errors", "log", "contracts"},
	"handler":               {"handler/dto", "usecase/command", "usecase/orchestration", "usecase/procedure", "usecase/query", "domain/集約/vo", "domain/vo", "目的", "clock", "shared/vo", "errors", "failure", "log", "contracts", "gen"},
	"handler/dto":           {"usecase/command", "usecase/orchestration", "usecase/procedure", "usecase/query", "domain/集約/vo", "domain/vo", "shared/vo", "errors", "contracts", "gen"},
	"目的":                    {"目的", "shared/vo", "errors", "failure", "log", "clock", "idgen", "rdb", "config", "gen"},
	"contracts":             {"shared/vo", "errors"},
	"shared/vo":             {"errors"},
}

// oneAggregate は、一つのファイルが一つの集約だけを使う置き場である。
var oneAggregate = []string{"usecase/command", "repository", "repository/marshaller"}

// crosscutting は、横断的関心事のうち、本番のコードが使うものである。どのコンテキストからも使える。
var crosscutting = []string{"errors", "failure", "log", "clock", "idgen", "tx", "rdb", "config"}

// testOnly は、テストだけが使うコードの置き場の名前である。通常のファイルとして書くので、本番のコードが使わないかを見る。
const testOnly = "テストの置き場"

// ownsInterface は、interface を定義する置き場である。直下の mock/ を、その mock の置き場と読む。
var ownsInterface = []string{"domain/集約", "usecase/command", "usecase/orchestration", "usecase/procedure", "usecase/query", "目的"}

func run(pass *analysis.Pass) (any, error) {
	if pass.Module == nil {
		return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
	}
	from, ok := locate(pass.Module.Path, strings.TrimSuffix(pass.Pkg.Path(), "_test"))
	if !ok {
		return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
	}
	for _, file := range pass.Files {
		name := pass.Fset.Position(file.Pos()).Filename
		if !strings.HasSuffix(name, ".go") || strings.HasSuffix(name, "_test.go") { // .go で終わらないのは、go test が作る main である
			continue
		}
		if from.layer == "" {
			pass.Reportf(file.Name.Pos(), "木に無い置き場である")
			break // package に一度だけ知らせる
		}
		if ast.IsGenerated(file) {
			continue
		}
		if err := check(pass, file, from); err != nil {
			return nil, err
		}
	}
	return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
}

func check(pass *analysis.Pass, file *ast.File, from place) error {
	used := "" // このファイルが初めに使った集約
	for _, spec := range file.Imports {
		path, err := strconv.Unquote(spec.Path.Value)
		if err != nil {
			return err
		}
		to, ok := locate(pass.Module.Path, path)
		switch {
		case !ok && !strings.HasPrefix(path, pass.Module.Path+"/tools/"):
		case !ok:
			pass.Reportf(spec.Pos(), "%s は、tools の下を import しない。検査の外を通って、境界を越えられる", from.layer)
		case crosses(from, to):
			pass.Reportf(spec.Pos(), "コンテキスト %s は、別のコンテキスト %s のコードを使わない。contracts のメッセージか、相手の API を通す。意味も条件も同じ値なら shared/vo に置く", from.context, to.context)
		case !permitted(from, to):
			pass.Reportf(spec.Pos(), "%s は、この %s を import しない", from.layer, to.layer)
		case to.layer != "domain/集約" || !slices.Contains(oneAggregate, from.layer):
		case used == "":
			used = to.aggregate
		case used != to.aggregate:
			pass.Reportf(spec.Pos(), "%s のファイルは、一つの集約だけを使う。%s と %s を一緒に使う操作は usecase/orchestration に置く", from.layer, used, to.aggregate)
		}
	}
	return nil
}

// crosses は、境界づけられたコンテキストの境界をまたぐかを返す。組み立ては、どのコンテキストにも属さないので当たらない。
func crosses(from, to place) bool {
	return from.context != "" && to.context != "" && from.context != to.context
}

func permitted(from, to place) bool {
	if to.layer == "txcontext" { // 参加させる tx と、取り出す rdb だけ
		return from.layer == "tx" || from.layer == "rdb"
	}
	if slices.Contains(crosscutting, from.layer) {
		return slices.Contains(crosscutting, to.layer)
	}
	switch from.layer {
	case testOnly: // 横断のテストの部品は、業務を知らない
		return from.context != "" || to.context == "" && to.layer != "shared/vo"
	case "app":
		return to.layer != testOnly
	}
	return slices.ContainsFunc(allowed[from.layer], func(rule string) bool {
		if layer, ok := strings.CutPrefix(rule, "自分の "); ok {
			return layer == to.layer && from.aggregate == to.aggregate
		}
		return rule == to.layer
	})
}

// locate は、置き場を読み取る。ほかの module と tools では false を返し、読み取れない package には空の置き場を返す。
func locate(module, path string) (place, bool) {
	rel, ok := strings.CutPrefix(path+"/", module+"/")
	if !ok || strings.HasPrefix(rel, "tools/") {
		return place{layer: "", context: "", aggregate: ""}, false
	}
	segments := strings.Split(strings.TrimSuffix(rel, "/"), "/")
	return read(segments), true
}

// read は、置き場を位置で読み取る。名前だけで決めると、同じ名前を別の場所に置いた package が、検査を免れる。
func read(segments []string) place {
	at := place{layer: "", context: "", aggregate: ""}
	last := len(segments) - 1
	if segments[last] == "mock" && last > 0 {
		owner := read(segments[:last])
		if slices.Contains(ownsInterface, owner.layer) || slices.Contains(crosscutting, owner.layer) {
			return place{layer: testOnly, context: owner.context, aggregate: owner.aggregate}
		}
	}
	switch {
	case segments[0] == "gen":
		at.layer = "gen"
	case segments[0] == "internal":
		return shared(segments[1:])
	case len(segments) == 3 && segments[1] == "cmd":
		at.layer = "app"
	case len(segments) >= 3 && segments[1] == "internal":
		return deployed(segments[2:])
	}
	return at
}

// shared は、root の internal の下を読み取る。コンテキスト、共有する値、横断的関心事、コンテキストの間のメッセージだけを置ける。
func shared(rest []string) place {
	at := place{layer: "", context: "", aggregate: ""}
	switch {
	case len(rest) >= 3 && rest[0] == "contexts":
		return business(rest[1], rest[2:])
	case len(rest) == 2 && rest[0] == "crosscutting" && slices.Contains(crosscutting, rest[1]):
		at.layer = rest[1]
	case slices.Equal(rest, []string{"shared", "vo"}):
		at.layer = "shared/vo"
	case slices.Equal(rest, []string{"crosscutting", "internal", "txcontext"}):
		at.layer = "txcontext"
	case len(rest) >= 2 && rest[0] == "crosscutting" && slices.Contains([]string{"dockertest", "integrationtest"}, rest[1]):
		at.layer = testOnly
	case len(rest) == 2 && rest[0] == "contracts":
		at.layer = "contracts"
	}
	return at
}

// business は、一つのコンテキストの中を読み取る。
func business(context string, rest []string) place {
	at := place{layer: "", context: context, aggregate: ""}
	switch layer := strings.Join(rest, "/"); {
	case slices.Contains([]string{
		"domain/event", "domain/vo", "usecase/command", "usecase/orchestration", "usecase/query",
		"repository", "repository/marshaller", "repository/sqlcgen", "query", "query/sqlcgen",
	}, layer):
		at.layer = layer
	case layer == "testsqlcgen" || layer == "repository/builders":
		at.layer = testOnly
	case rest[0] == "domain" && len(rest) == 2:
		at.layer, at.aggregate = "domain/集約", rest[1]
	case rest[0] == "domain" && len(rest) == 3 && rest[2] == "vo":
		at.layer, at.aggregate = "domain/集約/vo", rest[1]
	case len(rest) == 3 && rest[0] == "usecase" && rest[1] == "procedure":
		at.layer = "usecase/procedure"
	case len(rest) == 2 && rest[0] == "external":
		at.layer = "external"
	}
	return at
}

// deployed は、配備単位の internal の下を読み取る。
func deployed(rest []string) place {
	at := place{layer: "", context: "", aggregate: ""}
	switch {
	case slices.Equal(rest, []string{"app"}):
		at.layer = "app"
	case rest[0] == "handler":
		if len(rest) == 2 {
			at.layer, at.context = "handler", rest[1]
		}
		if len(rest) == 3 && rest[2] == "dto" {
			at.layer, at.context = "handler/dto", rest[1]
		}
	case len(rest) == 1 && !slices.Contains([]string{"contexts", "crosscutting", "shared"}, rest[0]):
		at.layer = "目的"
	}
	return at
}
