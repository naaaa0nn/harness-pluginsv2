// closedtypes は、取りうる形が決まっている型を、漏れなく、検証した値だけで使っているかを確かめる。
//
// 封じた interface（非公開のメソッドを持つ。error は除く）、封じた値（非公開の項目だけの struct と、二つ以上の package 変数）、
// 検証する型（非公開の項目だけの struct と、それを返す New* か Parse*）を対象にする。
// どれも型の形と置き場だけで決まるので、同じコードには、いつも同じ答えを返す。生成したコードは見ない。
//
// main.go は宣言と空の値、branch.go は場合の分け方、change.go は書き換えと捨てた結果を見る。restore.go は保存値から作る所を見る。shape.go は型の形を読む。
package main

import (
	"go/ast"
	"go/token"
	"go/types"
	"strings"

	"golang.org/x/tools/go/analysis"
	"golang.org/x/tools/go/analysis/singlechecker"
	"golang.org/x/tools/go/types/typeutil"
)

func main() { singlechecker.Main(analyzer) }

var analyzer = &analysis.Analyzer{
	Name: "closedtypes",
	Doc:  "取りうる形が決まっている型を、漏れなく、検証した値だけで使っているかを確かめる",
	Run:  run,
}

type checker struct {
	*analysis.Pass
	results  *types.Tuple        // いま見ている関数の戻り値
	unset    map[*types.Var]bool // 宣言しただけで、一度も値を入れていない error の変数
	allowed  map[ast.Node]bool   // 失敗と一緒に返す空の値、比べる空の値、comma-ok で受ける式、代入の左辺
	replaced map[place]bool      // 局所変数の値の項目のうち、新しい値を入れたもの
}

func run(pass *analysis.Pass) (any, error) {
	for _, file := range pass.Files {
		if ast.IsGenerated(file) {
			continue
		}
		c := &checker{Pass: pass, results: nil, unset: unsetErrors(pass.TypesInfo, file), allowed: map[ast.Node]bool{}, replaced: map[place]bool{}}
		c.declarations(file)
		test := strings.HasSuffix(pass.Fset.Position(file.Pos()).Filename, "_test.go")
		ast.PreorderStack(file, nil, func(n ast.Node, stack []ast.Node) bool {
			if ret, ok := n.(*ast.ReturnStmt); ok {
				c.results = c.enclosing(stack)
				c.initial(ret, stack)
			}
			c.closedUse(n)
			if !test && !c.judged(n, stack) {
				c.unverified(n)
				c.branches(n, stack)
				c.changes(n, stack)
				c.discarded(n)
			}
			return true
		})
	}
	restores := &checker{Pass: pass, results: nil, unset: nil, allowed: nil, replaced: nil}
	restores.restored()
	return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
}

// initial は、失敗を返さない New* が、自分の型の空の値を返す所を通す。空の値から始めると、型の持ち主が決めている。
func (c *checker) initial(ret *ast.ReturnStmt, stack []ast.Node) {
	fn, ok := stack[len(stack)-2].(*ast.FuncDecl)
	if ok && strings.HasPrefix(fn.Name.Name, "New") && c.results.Len() == 1 && len(ret.Results) == 1 {
		c.allowed[ast.Unparen(ret.Results[0])] = true
	}
}

// enclosing は、return が属する関数の戻り値の型を返す。
func (c *checker) enclosing(stack []ast.Node) *types.Tuple {
	for i := len(stack) - 1; i >= 0; i-- {
		switch fn := stack[i].(type) {
		case *ast.FuncLit:
			if sig, ok := c.TypesInfo.TypeOf(fn).(*types.Signature); ok {
				return sig.Results()
			}
		case *ast.FuncDecl:
			if obj, ok := c.TypesInfo.Defs[fn.Name].(*types.Func); ok {
				return obj.Signature().Results()
			}
		}
	}
	return nil
}

// declarations は、宣言の形を見る。印の付け忘れは、gochecksumtype が何も言わずに通すからである。
func (c *checker) declarations(file *ast.File) {
	for _, decl := range file.Decls {
		if fn, ok := decl.(*ast.FuncDecl); ok {
			c.method(fn)
		}
		gen, ok := decl.(*ast.GenDecl)
		if !ok {
			continue
		}
		for _, spec := range gen.Specs {
			switch spec := spec.(type) {
			case *ast.TypeSpec:
				named, ok := c.TypesInfo.Defs[spec.Name].Type().(*types.Named)
				if !ok {
					continue
				}
				if c.open(named) {
					c.Reportf(spec.Pos(), "状態の型が共通して満たす %s が、封じられていない。非公開のメソッドを足し、//sumtype:decl を付ける", spec.Name.Name)
				}
				if c.closedInterface(named) && !marked(gen.Doc) && !marked(spec.Doc) {
					c.Reportf(spec.Pos(), "封じた interface %s に //sumtype:decl が無い", spec.Name.Name)
				}
				if _, basic := named.Underlying().(*types.Basic); basic && c.constants(named) >= 2 {
					c.Reportf(spec.Pos(), "列挙 %s は、型変換で列挙の外の値を作れる。非公開の項目を持つ struct と package 変数にする", spec.Name.Name)
				}
			case *ast.ValueSpec:
				for _, value := range spec.Values {
					c.mapLiteral(value)
				}
			}
		}
	}
}

func marked(doc *ast.CommentGroup) bool {
	if doc == nil {
		return false
	}
	for _, line := range doc.List {
		if line.Text == "//sumtype:decl" {
			return true
		}
	}
	return false
}

// mapLiteral は、package 変数の対応表に、封じた値がすべて載っているかを見る。
func (c *checker) mapLiteral(expr ast.Expr) {
	lit, ok := expr.(*ast.CompositeLit)
	if !ok {
		return
	}
	m, ok := c.TypesInfo.TypeOf(lit).Underlying().(*types.Map)
	if !ok {
		return
	}
	var keys []ast.Expr
	for _, elt := range lit.Elts {
		if pair, ok := elt.(*ast.KeyValueExpr); ok {
			keys = append(keys, pair.Key)
		}
	}
	c.missing(lit, m.Key(), keys, "対応表")
}

// closedUse は、封じた型の使い方を見る。テストのコードにも当てる。
func (c *checker) closedUse(n ast.Node) {
	c.conversions(n, c.pointer)
	switch n := n.(type) {
	case *ast.SwitchStmt:
		if n.Tag == nil {
			return
		}
		var cases []ast.Expr
		for _, clause := range n.Body.List {
			if clause, ok := clause.(*ast.CaseClause); ok {
				cases = append(cases, clause.List...)
			}
		}
		c.missing(n, c.TypesInfo.TypeOf(n.Tag), cases, "switch")
	case *ast.AssignStmt:
		if n.Tok == token.DEFINE {
			return
		}
		for _, lhs := range n.Lhs {
			if v := c.packageVar(lhs); v != nil && len(c.values(v.Type())) > 0 {
				c.Reportf(lhs.Pos(), "封じた値 %s を書き換えている", v.Name())
			}
		}
	case *ast.StructType:
		for _, field := range n.Fields.List {
			if len(field.Names) == 0 && c.closedInterface(c.TypesInfo.TypeOf(field.Type)) {
				c.Reportf(field.Pos(), "封じた interface を埋め込むと、外から新しい形を足せる")
			}
		}
	}
}

func (c *checker) missing(at ast.Node, t types.Type, exprs []ast.Expr, where string) {
	values := c.values(t)
	if len(values) == 0 {
		return
	}
	seen := map[types.Object]bool{}
	for _, expr := range exprs {
		if v := c.packageVar(expr); v != nil {
			seen[v] = true
		}
	}
	var names []string
	for _, v := range values {
		if !seen[v] {
			names = append(names, v.Name())
		}
	}
	if len(names) > 0 {
		c.Reportf(at.Pos(), "%sに、封じた値が足りない: %s", where, strings.Join(names, ", "))
	}
}

// unverified は、検証を通っていない値が生まれる所を見る。失敗と一緒に返す空の値は通す。
func (c *checker) unverified(n ast.Node) {
	info := c.TypesInfo
	c.conversions(n, c.absent)
	switch n := n.(type) {
	case *ast.ReturnStmt:
		if len(n.Results) > 1 && c.failure(n.Results[len(n.Results)-1]) {
			for _, r := range n.Results {
				c.allowed[ast.Unparen(r)] = true
			}
		}
	case *ast.BinaryExpr:
		if n.Op == token.EQL || n.Op == token.NEQ { // 空の値と比べて、拒むためである
			c.allowed[ast.Unparen(n.X)], c.allowed[ast.Unparen(n.Y)] = true, true
		}
	case *ast.AssignStmt:
		for _, lhs := range n.Lhs {
			c.allowed[ast.Unparen(lhs)] = true
		}
		if len(n.Lhs) == 2 && len(n.Rhs) == 1 {
			if _, isMap := ast.Unparen(n.Rhs[0]).(*ast.IndexExpr); isMap {
				c.allowed[ast.Unparen(n.Rhs[0])] = true
			}
		}
	case *ast.CompositeLit:
		if c.allowed[n] {
			return
		}
		if len(n.Elts) == 0 && c.verified(info.TypeOf(n)) {
			c.Reportf(n.Pos(), "%s の空の値は、検証を通っていない", typeName(info.TypeOf(n)))
			return
		}
		c.omitted(n)
	case *ast.ValueSpec:
		if n.Type == nil || len(n.Values) > 0 {
			return
		}
		if t := info.TypeOf(n.Type); c.verified(t) || c.closedInterface(t) {
			c.Reportf(n.Pos(), "%s の空の値は、検証を通っていない", typeName(t))
		}
	case *ast.CallExpr:
		if fn := typeutil.StaticCallee(info, n); fn != nil && (fn.FullName() == "slices.Contains" || fn.FullName() == "slices.Index") {
			c.allowed[ast.Unparen(n.Args[1])] = true // 空の値が混ざっていれば、拒むためである
		}
		c.allocated(n)
	case *ast.IndexExpr:
		m, ok := info.TypeOf(n.X).Underlying().(*types.Map)
		if ok && !c.allowed[n] && (c.verified(m.Elem()) || c.closedInterface(m.Elem())) {
			c.Reportf(n.Pos(), "対応表に無いとき、検証を通っていない %s になる。二つの値で受けて、無い場合を扱う", typeName(m.Elem()))
		}
	case *ast.TypeAssertExpr:
		if n.Type != nil && c.closedInterface(info.TypeOf(n.X)) {
			c.Reportf(n.Pos(), "封じた interface %s を型アサーションで分けている。型 switch か、interface のメソッドにする", typeName(info.TypeOf(n.X)))
		}
	}
}

// parameter は、i 番目の引数を受ける型を返す。可変長の引数は、要素の型にする。
func parameter(sig *types.Signature, i int, spread bool) types.Type {
	last := sig.Params().Len() - 1
	if !sig.Variadic() || i < last || spread {
		if i > last {
			return nil // f(g()) のように、一つの式が複数の引数を渡す形
		}
		return sig.Params().At(i).Type()
	}
	if s, ok := sig.Params().At(last).Type().(*types.Slice); ok {
		return s.Elem()
	}
	return nil
}

// allocated は、new が作る、検証を通っていない空の値を見る。
func (c *checker) allocated(call *ast.CallExpr) {
	id, ok := ast.Unparen(call.Fun).(*ast.Ident)
	if !ok || c.TypesInfo.Uses[id] != types.Universe.Lookup("new") || !c.TypesInfo.Types[call.Args[0]].IsType() {
		return
	}
	if t := c.TypesInfo.TypeOf(call.Args[0]); c.verified(t) {
		c.Reportf(call.Pos(), "%s の空の値は、検証を通っていない", typeName(t))
	}
}

// conversions は、値を別の型の置き場へ渡す所（戻り値、代入、宣言、引数、変換、要素、チャネルへの送信）ごとに、渡す式と、受ける型を see へ渡す。
func (c *checker) conversions(n ast.Node, see func(expr ast.Expr, to types.Type)) {
	info := c.TypesInfo
	switch n := n.(type) {
	case *ast.ReturnStmt:
		if c.results == nil || c.results.Len() != len(n.Results) || len(n.Results) > 1 && c.failure(n.Results[len(n.Results)-1]) {
			return
		}
		for i, r := range n.Results {
			see(r, c.results.At(i).Type())
		}
	case *ast.AssignStmt:
		if len(n.Lhs) == len(n.Rhs) {
			for i, r := range n.Rhs {
				see(r, info.TypeOf(n.Lhs[i]))
			}
		}
	case *ast.ValueSpec:
		if n.Type != nil {
			for _, value := range n.Values {
				see(value, info.TypeOf(n.Type))
			}
		}
	case *ast.CallExpr:
		if info.Types[n.Fun].IsType() {
			see(n.Args[0], info.TypeOf(n.Fun))
		} else if sig, ok := types.Unalias(info.TypeOf(n.Fun)).(*types.Signature); ok {
			for i, arg := range n.Args {
				see(arg, parameter(sig, i, n.Ellipsis.IsValid()))
			}
		}
	case *ast.CompositeLit:
		c.elements(n, see)
	case *ast.SendStmt:
		if ch, ok := info.TypeOf(n.Chan).Underlying().(*types.Chan); ok {
			see(n.Value, ch.Elem())
		}
	}
}

// elements は、struct の項目と、slice、配列、map の要素を見る。
func (c *checker) elements(lit *ast.CompositeLit, see func(expr ast.Expr, to types.Type)) {
	for i, elt := range lit.Elts {
		value, to := elt, types.Type(nil)
		pair, keyed := elt.(*ast.KeyValueExpr)
		if keyed {
			value = pair.Value
		}
		switch t := c.TypesInfo.TypeOf(lit).Underlying().(type) {
		case *types.Struct:
			if !keyed {
				to = t.Field(i).Type()
			} else if key, ok := pair.Key.(*ast.Ident); ok {
				to = c.TypesInfo.TypeOf(key)
			}
		case interface{ Elem() types.Type }:
			to = t.Elem()
		}
		see(value, to)
	}
}

// pointer は、封じた interface へ、状態の型のポインタを渡しているかを見る。具象型のポインタのまま使う所は通す。
func (c *checker) pointer(expr ast.Expr, to types.Type) {
	if to == nil || !c.closedInterface(to) {
		return
	}
	p, ok := types.Unalias(c.TypesInfo.TypeOf(expr)).(*types.Pointer)
	if !ok {
		return
	}
	if named, ok := types.Unalias(p.Elem()).(*types.Named); ok && c.own(named) && c.variant(named) {
		c.Reportf(expr.Pos(), "%s のポインタは、封じた interface を満たすのに、値の case に当たらない", named.Obj().Name())
	}
}

// omitted は、書き忘れると不正な値が残る項目を見る。空のままで意味を持つ項目（任意の文字列、回数、ポインタなど）は、書かなくてよい。
func (c *checker) omitted(lit *ast.CompositeLit) {
	named, ok := types.Unalias(c.TypesInfo.TypeOf(lit)).(*types.Named)
	if !ok || !c.own(named) {
		return
	}
	s, ok := named.Underlying().(*types.Struct)
	if !ok {
		return
	}
	written := map[string]bool{}
	for _, elt := range lit.Elts {
		kv, ok := elt.(*ast.KeyValueExpr)
		if !ok {
			return // 項目名を書かない形は、足りなければコンパイルが止める
		}
		if key, ok := kv.Key.(*ast.Ident); ok {
			written[key.Name] = true
		}
	}
	var names []string
	for f := range s.Fields() {
		if !written[f.Name()] && (f.Exported() || f.Pkg() == c.Pkg) && c.invalidWhenZero(f.Type()) {
			names = append(names, f.Name())
		}
	}
	if len(names) > 0 {
		c.Reportf(lit.Pos(), "%s に、書き忘れると不正な値が残る項目がある: %s", typeName(named), strings.Join(names, ", "))
	}
}

// invalidWhenZero は、空の値が不正な型か、それを項目に持つ struct かを見る。
func (c *checker) invalidWhenZero(t types.Type) bool {
	if c.verified(t) || c.closedInterface(t) {
		return true
	}
	named, ok := types.Unalias(t).(*types.Named)
	if !ok || !c.own(named) {
		return false
	}
	s, ok := named.Underlying().(*types.Struct)
	if !ok {
		return false
	}
	for f := range s.Fields() {
		if c.invalidWhenZero(f.Type()) {
			return true
		}
	}
	return false
}

// absent は、封じた interface に、何でもない値（nil）を渡しているかを見る。
func (c *checker) absent(expr ast.Expr, to types.Type) {
	id, ok := ast.Unparen(expr).(*ast.Ident)
	if !ok || to == nil || !c.closedInterface(to) {
		return
	}
	if _, isNil := c.TypesInfo.Uses[id].(*types.Nil); isNil {
		c.Reportf(expr.Pos(), "封じた interface %s に nil を入れている", typeName(to))
	}
}

// unsetErrors は、var err error と宣言したまま、値を入れる所が一つも無い変数を集める。中身は、いつも nil である。
func unsetErrors(info *types.Info, file *ast.File) map[*types.Var]bool {
	unset := map[*types.Var]bool{}
	ast.Inspect(file, func(n ast.Node) bool {
		spec, ok := n.(*ast.ValueSpec)
		if !ok || len(spec.Values) > 0 {
			return true
		}
		for _, name := range spec.Names {
			v, ok := info.Defs[name].(*types.Var)
			if ok && v.Parent() != v.Pkg().Scope() && types.Identical(v.Type(), types.Universe.Lookup("error").Type()) {
				unset[v] = true
			}
		}
		return true
	})
	written := func(expr ast.Expr) {
		if id, ok := ast.Unparen(expr).(*ast.Ident); ok {
			if v, ok := info.Uses[id].(*types.Var); ok {
				delete(unset, v)
			}
		}
	}
	ast.Inspect(file, func(n ast.Node) bool {
		switch n := n.(type) {
		case *ast.AssignStmt:
			for _, lhs := range n.Lhs {
				written(lhs)
			}
		case *ast.RangeStmt:
			written(n.Key)
			written(n.Value)
		case *ast.UnaryExpr:
			if n.Op == token.AND {
				written(n.X)
			}
		}
		return true
	})
	return unset
}

// failure は、最後の戻り値が失敗（nil でない error か false）かを見る。
func (c *checker) failure(last ast.Expr) bool {
	info := c.TypesInfo
	if id, ok := ast.Unparen(last).(*ast.Ident); ok && (id.Name == "nil" || id.Name == "true") {
		return false
	}
	if id, ok := ast.Unparen(last).(*ast.Ident); ok {
		if v, ok := info.Uses[id].(*types.Var); ok && c.unset[v] {
			return false
		}
	}
	t := info.TypeOf(last)
	if types.AssignableTo(t, types.Universe.Lookup("error").Type()) {
		return true
	}
	id, ok := ast.Unparen(last).(*ast.Ident)
	return ok && id.Name == "false"
}
