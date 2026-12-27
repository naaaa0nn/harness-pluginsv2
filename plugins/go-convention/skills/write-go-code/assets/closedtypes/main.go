// closedtypes は、取りうる形が決まっている型を、漏れなく、検証した値だけで使っているかを確かめる。
//
// 閉じた interface（非公開のメソッドを持つ）、閉じた値（非公開の項目だけの struct と、二つ以上の package 変数）、
// 検証する型（非公開の項目だけの struct と、それを返す New* か Parse*）を対象にする。
// どれも型の形だけで決まるので、同じコードには、いつも同じ答えを返す。生成したコードは見ない。
package main

import (
	"go/ast"
	"go/token"
	"go/types"
	"strings"

	"golang.org/x/tools/go/analysis"
	"golang.org/x/tools/go/analysis/singlechecker"
)

func main() { singlechecker.Main(analyzer) }

var analyzer = &analysis.Analyzer{
	Name: "closedtypes",
	Doc:  "取りうる形が決まっている型を、漏れなく、検証した値だけで使っているかを確かめる",
	Run:  run,
}

type checker struct {
	*analysis.Pass
	results *types.Tuple        // いま見ている関数の戻り値
	unset   map[*types.Var]bool // 宣言しただけで、一度も値を入れていない error の変数
	allowed map[ast.Node]bool   // 失敗と一緒に返す空の値、comma-ok で受ける式、代入の左辺
}

func run(pass *analysis.Pass) (any, error) {
	for _, file := range pass.Files {
		if ast.IsGenerated(file) {
			continue
		}
		c := &checker{Pass: pass, results: nil, unset: unsetErrors(pass.TypesInfo, file), allowed: map[ast.Node]bool{}}
		c.declarations(file)
		test := strings.HasSuffix(pass.Fset.Position(file.Pos()).Filename, "_test.go")
		ast.PreorderStack(file, nil, func(n ast.Node, stack []ast.Node) bool {
			if _, ok := n.(*ast.ReturnStmt); ok {
				c.results = c.enclosing(stack)
			}
			c.closedUse(n)
			if !test {
				c.unverified(n)
			}
			return true
		})
	}
	return nil, nil //nolint:nilnil // analysis は、結果を渡さない検査に nil を求める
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
				if c.closedInterface(named) && !marked(gen.Doc) && !marked(spec.Doc) {
					c.Reportf(spec.Pos(), "閉じた interface %s に //sumtype:decl が無い", spec.Name.Name)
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

// mapLiteral は、package 変数の対応表に、閉じた値がすべて載っているかを見る。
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

// closedUse は、閉じた型の使い方を見る。テストのコードにも当てる。
func (c *checker) closedUse(n ast.Node) {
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
				c.Reportf(lhs.Pos(), "閉じた値 %s を書き換えている", v.Name())
			}
		}
	case *ast.UnaryExpr:
		if n.Op != token.AND {
			return
		}
		if named, ok := types.Unalias(c.TypesInfo.TypeOf(n.X)).(*types.Named); ok && c.own(named) && c.variant(named) {
			c.Reportf(n.Pos(), "%s のポインタは、閉じた interface を満たすのに、値の case に当たらない", named.Obj().Name())
		}
	case *ast.StructType:
		for _, field := range n.Fields.List {
			if len(field.Names) == 0 && c.closedInterface(c.TypesInfo.TypeOf(field.Type)) {
				c.Reportf(field.Pos(), "閉じた interface を埋め込むと、外から新しい形を足せる")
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
		c.Reportf(at.Pos(), "%sに、閉じた値が足りない: %s", where, strings.Join(names, ", "))
	}
}

// unverified は、検証を通っていない値が生まれる所を見る。失敗と一緒に返す空の値は通す。
func (c *checker) unverified(n ast.Node) {
	info := c.TypesInfo
	switch n := n.(type) {
	case *ast.ReturnStmt:
		if len(n.Results) > 1 && c.failure(n.Results[len(n.Results)-1]) {
			for _, r := range n.Results {
				c.allowed[ast.Unparen(r)] = true
			}
			return
		}
		if c.results != nil && c.results.Len() == len(n.Results) {
			for i, r := range n.Results {
				c.absent(r, c.results.At(i).Type())
			}
		}
	case *ast.AssignStmt:
		for _, lhs := range n.Lhs {
			c.allowed[ast.Unparen(lhs)] = true
		}
		if len(n.Lhs) == len(n.Rhs) {
			for i, r := range n.Rhs {
				c.absent(r, info.TypeOf(n.Lhs[i]))
			}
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
		if sig, ok := types.Unalias(info.TypeOf(n.Fun)).(*types.Signature); ok && !sig.Variadic() && sig.Params().Len() == len(n.Args) {
			for i, arg := range n.Args {
				c.absent(arg, sig.Params().At(i).Type())
			}
		}
		if id, ok := ast.Unparen(n.Fun).(*ast.Ident); ok && len(n.Args) == 1 {
			if b, ok := info.Uses[id].(*types.Builtin); ok && b.Name() == "new" && info.Types[n.Args[0]].IsType() && c.verified(info.TypeOf(n.Args[0])) {
				c.Reportf(n.Pos(), "%s の空の値は、検証を通っていない", typeName(info.TypeOf(n.Args[0])))
			}
		}
	case *ast.IndexExpr:
		m, ok := info.TypeOf(n.X).Underlying().(*types.Map)
		if ok && !c.allowed[n] && (c.verified(m.Elem()) || c.closedInterface(m.Elem())) {
			c.Reportf(n.Pos(), "対応表に無いとき、検証を通っていない %s になる。二つの値で受けて、無い場合を扱う", typeName(m.Elem()))
		}
	case *ast.TypeAssertExpr:
		if n.Type != nil && c.closedInterface(info.TypeOf(n.X)) {
			c.Reportf(n.Pos(), "閉じた interface %s を型アサーションで分けている。型 switch か、interface のメソッドにする", typeName(info.TypeOf(n.X)))
		}
	}
}

// omitted は、struct の書き忘れた項目を見る。Go は、書かなかった項目を黙って空の値にするからである。
func (c *checker) omitted(lit *ast.CompositeLit) {
	named, ok := types.Unalias(c.TypesInfo.TypeOf(lit)).(*types.Named)
	if !ok || !c.own(named) {
		return
	}
	s, ok := named.Underlying().(*types.Struct)
	if !ok {
		return
	}
	// protobuf の生成型は、書かないことに意味がある。
	if m, _, _ := types.LookupFieldOrMethod(named, true, nil, "ProtoReflect"); m != nil {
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
		if !written[f.Name()] && (f.Exported() || f.Pkg() == c.Pkg) && !readyWhenZero(f.Type()) {
			names = append(names, f.Name())
		}
	}
	if len(names) > 0 {
		c.Reportf(lit.Pos(), "%s に、書いていない項目がある: %s", typeName(named), strings.Join(names, ", "))
	}
}

// readyWhenZero は、空の値のまま使うと決まっている、同期のための型かを見る。
func readyWhenZero(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	return ok && named.Obj().Pkg() != nil && (named.Obj().Pkg().Path() == "sync" || named.Obj().Pkg().Path() == "sync/atomic")
}

// absent は、閉じた interface に、何でもない値（nil）を渡しているかを見る。
func (c *checker) absent(expr ast.Expr, to types.Type) {
	id, ok := ast.Unparen(expr).(*ast.Ident)
	if !ok || to == nil || !c.closedInterface(to) {
		return
	}
	if _, isNil := c.TypesInfo.Uses[id].(*types.Nil); isNil {
		c.Reportf(expr.Pos(), "閉じた interface %s に nil を入れている", typeName(to))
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

// own は、型がこの module で宣言されているかを見る。ほかの module の空の値には、意味を持つもの（time.Time など）がある。
func (c *checker) own(named *types.Named) bool {
	pkg := named.Obj().Pkg()
	return pkg != nil && c.Module != nil && (pkg.Path() == c.Module.Path || strings.HasPrefix(pkg.Path(), c.Module.Path+"/"))
}

func (c *checker) closedInterface(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	if !ok || !c.own(named) {
		return false
	}
	iface, ok := named.Underlying().(*types.Interface)
	if !ok {
		return false
	}
	for m := range iface.Methods() {
		if !m.Exported() {
			return true
		}
	}
	return false
}

// variant は、値の型が、同じ package の閉じた interface を満たすかを見る。
func (c *checker) variant(named *types.Named) bool {
	if types.IsInterface(named) {
		return false
	}
	scope := named.Obj().Pkg().Scope()
	for _, name := range scope.Names() {
		tn, ok := scope.Lookup(name).(*types.TypeName)
		if ok && c.closedInterface(tn.Type()) && types.AssignableTo(named, tn.Type()) {
			return true
		}
	}
	return false
}

func hidden(t types.Type) (*types.Named, bool) {
	named, ok := types.Unalias(t).(*types.Named)
	if !ok {
		return nil, false
	}
	s, ok := named.Underlying().(*types.Struct)
	if !ok || s.NumFields() == 0 {
		return nil, false
	}
	for f := range s.Fields() {
		if f.Exported() {
			return nil, false
		}
	}
	return named, true
}

// values は、閉じた値の型なら、宣言された package 変数を返す。
func (c *checker) values(t types.Type) []*types.Var {
	named, ok := hidden(t)
	if !ok || !c.own(named) {
		return nil
	}
	scope := named.Obj().Pkg().Scope()
	var vars []*types.Var
	for _, name := range scope.Names() {
		v, ok := scope.Lookup(name).(*types.Var)
		if ok && types.Identical(v.Type(), named) && (v.Exported() || v.Pkg() == c.Pkg) {
			vars = append(vars, v)
		}
	}
	if len(vars) < 2 {
		return nil
	}
	return vars
}

// verified は、作る入口が決まっている型かを見る。
func (c *checker) verified(t types.Type) bool {
	named, ok := hidden(t)
	if !ok || !c.own(named) {
		return false
	}
	if len(c.values(named)) > 0 {
		return true
	}
	scope := named.Obj().Pkg().Scope()
	for _, name := range scope.Names() {
		fn, ok := scope.Lookup(name).(*types.Func)
		if !ok || !strings.HasPrefix(name, "New") && !strings.HasPrefix(name, "Parse") {
			continue
		}
		if results := fn.Signature().Results(); results.Len() > 0 && types.Identical(results.At(0).Type(), named) {
			return true
		}
	}
	return false
}

func (c *checker) constants(named *types.Named) int {
	n, scope := 0, named.Obj().Pkg().Scope()
	for _, name := range scope.Names() {
		if k, ok := scope.Lookup(name).(*types.Const); ok && types.Identical(k.Type(), named) {
			n++
		}
	}
	return n
}

func (c *checker) packageVar(expr ast.Expr) *types.Var {
	var id *ast.Ident
	switch e := ast.Unparen(expr).(type) {
	case *ast.Ident:
		id = e
	case *ast.SelectorExpr:
		id = e.Sel
	default:
		return nil
	}
	v, ok := c.TypesInfo.Uses[id].(*types.Var)
	if !ok || v.Pkg() == nil || v.Parent() != v.Pkg().Scope() {
		return nil
	}
	return v
}

func typeName(t types.Type) string {
	return types.TypeString(t, func(p *types.Package) string { return p.Name() })
}
