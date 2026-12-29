// layers は、package の置き場から、import してよい相手を確かめる。
//
// 表と置き場の読み取り方は package-layout.md の構成に合わせてある。別の構成で使うなら、allowed と locate を直す。
// 置き場を読み取れない package は、違反として出す。読み取り方が構成と合わないまま、何も検査せずに通さないためである。
// テストのコード、生成したコード、tools の下は見ない。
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
	layer   string // 表の置き場
	context string // 業務文脈の directory。例: api/internal/lending
	unit    string // 集約か手順の directory。例: api/internal/lending/loan
}

// allowed は、置き場ごとに import してよい相手である。
// "自分の " は同じ集約か手順、"文脈の " は同じ業務文脈の中に限る。
var allowed = map[string][]string{
	"domain/vo":             {"errors", "shared/vo"},
	"domain":                {"自分の domain/vo", "errors", "shared/vo"},
	"usecase/command":       {"自分の domain", "自分の domain/vo", "tx", "errors", "idgen", "shared/vo"},
	"orchestration":         {"domain", "domain/vo", "tx", "errors", "idgen", "shared/vo"},
	"usecase/query":         {"文脈の domain/vo", "tx", "errors", "shared/vo"},
	"repository":            {"自分の domain", "自分の domain/vo", "自分の usecase", "自分の repository/marshaller", "自分の repository/sqlcgen", "rdb", "clock", "idgen", "errors", "shared/vo", "contracts"},
	"repository/marshaller": {"自分の domain", "自分の domain/vo", "自分の usecase", "自分の repository/sqlcgen", "rdb", "errors", "shared/vo", "contracts"},
	"query":                 {"自分の usecase/query", "文脈の domain/vo", "自分の query/sqlcgen", "rdb", "errors", "failure", "log", "shared/vo"},
	"usecase":               {"文脈の domain/vo", "tx", "errors", "failure", "idgen", "log", "shared/vo", "contracts"},
	"handler":               {"自分の handler/dto", "文脈の usecase/command", "文脈の orchestration", "文脈の usecase/query", "文脈の usecase", "文脈の domain/vo", "目的", "clock", "errors", "failure", "log", "shared/vo", "contracts", "gen"},
	"handler/dto":           {"文脈の usecase/command", "文脈の orchestration", "文脈の usecase/query", "文脈の usecase", "文脈の domain/vo", "errors", "shared/vo", "contracts", "gen"},
	"external":              {"usecase/command", "orchestration", "usecase", "目的", "domain/vo", "errors", "log", "shared/vo", "contracts"},
	"目的":                    {"errors", "failure", "log", "clock", "idgen", "rdb", "config", "shared/vo", "gen"},
	"shared/vo":             {"errors", "shared/vo"},
	"contracts":             {"errors", "shared/vo"},
}

// crosscutting は、横断的関心事のうち、本番のコードが使うものである。
var crosscutting = []string{"errors", "failure", "log", "clock", "idgen", "tx", "rdb", "config"}

// testOnly は、テストだけが使う置き場である。
var testOnly = []string{"builders", "mock", "testsqlcgen", "dockertest", "integrationtest"}

func run(pass *analysis.Pass) (any, error) {
	if pass.Module == nil {
		return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
	}
	from, ok := locate(pass.Module.Path, strings.TrimSuffix(pass.Pkg.Path(), "_test"))
	if !ok {
		return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
	}
	for _, file := range pass.Files {
		if ast.IsGenerated(file) || strings.HasSuffix(pass.Fset.Position(file.Pos()).Filename, "_test.go") {
			continue
		}
		if from.layer == "" {
			pass.Reportf(file.Name.Pos(), "木に無い置き場である")
			break // package に一度だけ知らせる
		}
		for _, spec := range file.Imports {
			path, err := strconv.Unquote(spec.Path.Value)
			if err != nil {
				return nil, err
			}
			if to, ok := locate(pass.Module.Path, path); ok && !permitted(from, to) {
				pass.Reportf(spec.Pos(), "%s は、この %s を import しない", from.layer, to.layer)
			}
		}
	}
	return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
}

// locate は、置き場を読み取る。ほかの module と tools では false を返し、読み取れない package には空の置き場を返す。
func locate(module, path string) (place, bool) {
	rel, ok := strings.CutPrefix(path+"/", module+"/")
	if !ok || strings.HasPrefix(rel, "tools/") {
		return place{layer: "", context: "", unit: ""}, false
	}
	segments := strings.Split(strings.TrimSuffix(rel, "/"), "/")
	only := func(layer string) (place, bool) { return place{layer: layer, context: "", unit: ""}, true }
	if slices.ContainsFunc(segments, func(s string) bool { return slices.Contains(testOnly, s) }) {
		return only("テストの置き場")
	}
	switch root := slices.Index(segments, "internal"); {
	case segments[0] == "gen":
		return only("gen")
	case root < 0:
		if slices.Contains(segments, "cmd") {
			return only("app")
		}
		return only("")
	case root == 0:
		return only(shared(segments[1:]))
	default:
		return business(segments[:root+1], segments[root+1:]), true
	}
}

// shared は、横断的な package と共有 package の置き場を読み取る。
func shared(rest []string) string {
	switch {
	case len(rest) == 2 && rest[0] == "crosscutting" && slices.Contains(crosscutting, rest[1]):
		return rest[1]
	case slices.Equal(rest, []string{"crosscutting", "internal", "txcontext"}):
		return "txcontext"
	case len(rest) >= 2 && rest[0] == "shared" && rest[1] == "vo":
		return "shared/vo"
	case len(rest) == 2 && rest[0] == "contracts":
		return "contracts"
	default:
		return ""
	}
}

// business は、配備単位の internal の下の置き場を読み取る。
func business(root, rest []string) place {
	switch {
	case rest[0] == "crosscutting" || rest[0] == "shared":
		return place{layer: shared(rest), context: "", unit: ""}
	case rest[0] == "app":
		return place{layer: "app", context: "", unit: ""}
	case rest[0] == "external" && len(rest) >= 2:
		return place{layer: "external", context: "", unit: ""}
	case len(rest) == 1:
		return place{layer: "目的", context: "", unit: ""}
	case len(rest) == 2:
		return place{layer: "", context: "", unit: ""}
	}
	context := strings.Join(slices.Concat(root, rest[:1]), "/")
	at := place{layer: strings.Join(rest[2:], "/"), context: context, unit: context + "/" + rest[1]}
	switch at.layer {
	case "usecase/command":
		if rest[1] == "orchestration" {
			at.layer = "orchestration"
		}
	case "domain", "domain/vo", "usecase", "usecase/query", "repository", "repository/marshaller", "repository/sqlcgen", "query", "query/sqlcgen", "handler", "handler/dto":
	default:
		at.layer = ""
	}
	return at
}

func permitted(from, to place) bool {
	if to.layer == "txcontext" { // 参加させる tx と、取り出す rdb だけ
		return from.layer == "tx" || from.layer == "rdb"
	}
	if slices.Contains(crosscutting, from.layer) {
		return slices.Contains(crosscutting, to.layer)
	}
	if from.layer == "テストの置き場" || from.layer == "app" && to.layer != "テストの置き場" {
		return true
	}
	return slices.ContainsFunc(allowed[from.layer], func(rule string) bool {
		if layer, ok := strings.CutPrefix(rule, "自分の "); ok {
			return layer == to.layer && from.unit == to.unit
		}
		if layer, ok := strings.CutPrefix(rule, "文脈の "); ok {
			return layer == to.layer && from.context == to.context
		}
		return rule == to.layer
	})
}
