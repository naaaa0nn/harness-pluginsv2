package main

import (
	"go/ast"
	"go/types"
	"slices"
	"strings"

	"golang.org/x/tools/go/types/typeutil"
)

// restoring は、保存値か設定から値を復元する置き場である。要求の値は、ここには届かない。
var restoring = []string{"repository", "query", "config", "cmd", "app"}

// restored は、値を作る関数の失敗を errors.Stored に通さない所を見る。
// 値を作る関数は出どころを知らずに「入力が不正」を返すので、そのまま返すと、保存データの誤りを利用者に直させることになる。
func (c *checker) restored() {
	path := c.Pkg.Path()
	if !slices.ContainsFunc(restoring, func(name string) bool { return placed(c.Pkg, name) }) || placed(c.Pkg, "builders") || strings.Contains(path+"/", "/usecase/") {
		return
	}
	var functions []*ast.FuncDecl
	for _, file := range c.Files {
		if ast.IsGenerated(file) || strings.HasSuffix(c.Fset.Position(file.Pos()).Filename, "_test.go") {
			continue
		}
		for _, decl := range file.Decls {
			if fn, ok := decl.(*ast.FuncDecl); ok && fn.Body != nil {
				functions = append(functions, fn)
			}
		}
	}
	// そのまま返すだけの非公開の関数は、値を作る関数の仲間とみなし、呼ぶ所を見る。
	relays := map[*types.Func]bool{}
	for grown := true; grown; {
		grown = false
		for _, fn := range functions {
			obj, ok := c.TypesInfo.Defs[fn.Name].(*types.Func)
			if ok && !fn.Name.IsExported() && !relays[obj] && len(c.returned(fn, relays)) > 0 {
				relays[obj], grown = true, true
			}
		}
	}
	for _, fn := range functions {
		direct := map[*ast.CallExpr]bool{}
		if !fn.Name.IsExported() {
			direct = c.returned(fn, relays)
		}
		handled := c.handled(fn)
		ast.Inspect(fn, func(n ast.Node) bool {
			if call, ok := n.(*ast.CallExpr); ok && c.constructor(call, relays) && !direct[call] && !handled[call] {
				c.Reportf(call.Pos(), "保存値か設定から作る値の失敗を、直後の if で errors.Stored に通していない")
			}
			return true
		})
	}
}

// constructor は、業務の値を作る、失敗しうる関数の呼び出しかを見る。
func (c *checker) constructor(call *ast.CallExpr, relays map[*types.Func]bool) bool {
	fn := typeutil.StaticCallee(c.TypesInfo, call)
	if fn == nil || fn.Pkg() == nil || !returnsError(fn.Signature().Results()) {
		return false
	}
	if relays[fn] {
		return true
	}
	value := placed(fn.Pkg(), "domain") || placed(fn.Pkg(), "vo") || placed(fn.Pkg(), "contracts")
	return value && fn.Signature().Recv() == nil &&
		slices.ContainsFunc([]string{"New", "Parse", "Restore"}, func(prefix string) bool { return strings.HasPrefix(fn.Name(), prefix) })
}

// returned は、return にそのまま渡した、値を作る関数の呼び出しを集める。
func (c *checker) returned(fn *ast.FuncDecl, relays map[*types.Func]bool) map[*ast.CallExpr]bool {
	calls := map[*ast.CallExpr]bool{}
	ast.Inspect(fn, func(n ast.Node) bool {
		if _, ok := n.(*ast.FuncLit); ok {
			return false
		}
		if ret, ok := n.(*ast.ReturnStmt); ok && len(ret.Results) == 1 {
			if call, ok := ast.Unparen(ret.Results[0]).(*ast.CallExpr); ok && c.constructor(call, relays) {
				calls[call] = true
			}
		}
		return true
	})
	return calls
}

// handled は、失敗を受けた直後の if が errors.Stored に通す呼び出しを集める。
func (c *checker) handled(fn *ast.FuncDecl) map[*ast.CallExpr]bool {
	calls := map[*ast.CallExpr]bool{}
	list := func(statements []ast.Stmt) {
		for i, s := range statements {
			check, ok := s.(*ast.IfStmt)
			if !ok {
				continue
			}
			made := check.Init
			if made == nil && i > 0 {
				made = statements[i-1]
			}
			assign, ok := made.(*ast.AssignStmt)
			if !ok || len(assign.Rhs) != 1 {
				continue
			}
			call, isCall := ast.Unparen(assign.Rhs[0]).(*ast.CallExpr)
			problem, isIdent := assign.Lhs[len(assign.Lhs)-1].(*ast.Ident)
			if isCall && isIdent && c.converts(check.Body, c.TypesInfo.ObjectOf(problem)) {
				calls[call] = true
			}
		}
	}
	ast.Inspect(fn, func(n ast.Node) bool {
		switch n := n.(type) {
		case *ast.BlockStmt:
			list(n.List)
		case *ast.CaseClause:
			list(n.Body)
		case *ast.CommClause:
			list(n.Body)
		}
		return true
	})
	return calls
}

// converts は、本体が失敗を errors.Stored に渡し、元のまま返す return を持たないかを見る。
func (c *checker) converts(body *ast.BlockStmt, problem types.Object) bool {
	stored, leaked := false, false
	ast.Inspect(body, func(n ast.Node) bool {
		if call, ok := n.(*ast.CallExpr); ok && c.stores(call) {
			id, isIdent := ast.Unparen(call.Args[0]).(*ast.Ident)
			stored = stored || isIdent && c.TypesInfo.Uses[id] == problem
		}
		ret, ok := n.(*ast.ReturnStmt)
		if !ok {
			return true
		}
		ast.Inspect(ret, func(n ast.Node) bool {
			if call, ok := n.(*ast.CallExpr); ok && c.stores(call) {
				return false
			}
			id, ok := n.(*ast.Ident)
			leaked = leaked || ok && c.TypesInfo.Uses[id] == problem
			return true
		})
		return true
	})
	return problem != nil && stored && !leaked
}

func (c *checker) stores(call *ast.CallExpr) bool {
	fn := typeutil.StaticCallee(c.TypesInfo, call)
	return fn != nil && fn.Name() == "Stored" && fn.Pkg() != nil && placed(fn.Pkg(), "errors")
}
