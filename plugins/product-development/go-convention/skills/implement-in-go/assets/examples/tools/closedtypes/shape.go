package main

import (
	"go/ast"
	"go/types"
	"slices"
	"strings"
)

// own は、型がこの module で宣言されているかを見る。ほかの module の空の値には、意味を持つもの（time.Time など）がある。
func (c *checker) own(named *types.Named) bool {
	pkg := named.Obj().Pkg()
	return pkg != nil && c.Module != nil && (pkg.Path() == c.Module.Path || strings.HasPrefix(pkg.Path(), c.Module.Path+"/"))
}

// failureType は、error である。
var failureType = types.Universe.Lookup("error").Type().Underlying().(*types.Interface) //nolint:errcheck,forcetypeassert // 言語が決めている

// closedInterface は、封じた interface かを見る。error を満たすものは、作れる所を限るために封じるので、場合を数えない。
// ほかの package の公開していない interface は、protobuf の oneof のように、未設定の nil に意味があるので外す。
func (c *checker) closedInterface(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	if !ok || !c.own(named) || !named.Obj().Exported() && named.Obj().Pkg() != c.Pkg {
		return false
	}
	iface, ok := named.Underlying().(*types.Interface)
	if !ok || types.Implements(iface, failureType) {
		return false
	}
	for m := range iface.Methods() {
		if !m.Exported() {
			return true
		}
	}
	return false
}

// open は、domain の公開した interface を、同じ package の二つ以上の型が満たすのに、封じていないかを見る。
// リポジトリの interfaceは、満たす型が別の package にあるので当たらない。
func (c *checker) open(named *types.Named) bool {
	iface, ok := named.Underlying().(*types.Interface)
	if !ok || !named.Obj().Exported() || !placed(named.Obj().Pkg(), "domain") || iface.NumMethods() == 0 || types.Implements(iface, failureType) || c.closedInterface(named) {
		return false
	}
	n, scope := 0, named.Obj().Pkg().Scope()
	for _, name := range scope.Names() {
		if tn, ok := scope.Lookup(name).(*types.TypeName); ok && !tn.IsAlias() && !types.IsInterface(tn.Type()) && satisfies(tn.Type(), named) {
			n++
		}
	}
	return n >= 2
}

// satisfies は、型の値かポインタが、interface を満たすかを見る。
func satisfies(t, iface types.Type) bool {
	return types.AssignableTo(t, iface) || types.AssignableTo(types.NewPointer(t), iface)
}

// variant は、型の値かポインタが、同じ package の、状態の型が共通して満たす interface を満たすかを見る。
func (c *checker) variant(named *types.Named) bool {
	if types.IsInterface(named) {
		return false
	}
	scope := named.Obj().Pkg().Scope()
	for _, name := range scope.Names() {
		tn, ok := scope.Lookup(name).(*types.TypeName)
		if !ok {
			continue
		}
		iface, ok := types.Unalias(tn.Type()).(*types.Named)
		if ok && (c.closedInterface(iface) || c.open(iface)) && satisfies(named, sameArguments(iface, named)) {
			return true
		}
	}
	return false
}

// sameArguments は、型引数を持つ interface を、variant と同じ型引数で具体化する。
func sameArguments(generic, variant *types.Named) types.Type {
	if variant.TypeArgs().Len() == 0 || generic.TypeParams().Len() != variant.TypeArgs().Len() {
		return generic
	}
	instance, err := types.Instantiate(nil, generic, slices.Collect(variant.TypeArgs().Types()), false)
	if err != nil {
		return generic
	}
	return instance
}

// fixed は、作った後に書き換えない型（sum type を成す型と、検証する型）かを見る。
func (c *checker) fixed(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	return ok && c.own(named) && (c.variant(named) || c.verified(named))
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

// values は、封じた値の型なら、宣言された package 変数を返す。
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
		if results := fn.Signature().Results(); results.Len() > 0 {
			if made, ok := types.Unalias(results.At(0).Type()).(*types.Named); ok && made.Origin() == named.Origin() {
				return true
			}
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

// generic は、どの型にも付けられるので、業務の値に固有の意味を持たないメソッドである。
var generic = []string{
	"String", "GoString", "Format", "IsZero", "Equal", "Compare", "Validate", "LogValue", "Scan",
	"MarshalJSON", "UnmarshalJSON", "MarshalJSONTo", "UnmarshalJSONFrom", "MarshalText", "UnmarshalText", "MarshalBinary", "UnmarshalBinary",
}

// method は、業務の型に定番の汎用メソッドが付いていないかと、業務のメソッドが返すイベントの名前を見る。
// ほかの名前のメソッドが値に固有かは、名前から決まらないので見ない。
func (c *checker) method(fn *ast.FuncDecl) {
	if fn.Recv != nil && (placed(c.Pkg, "domain") || placed(c.Pkg, "vo")) && slices.Contains(generic, fn.Name.Name) {
		c.Reportf(fn.Name.Pos(), "業務の型の %s は、その値に固有のメソッドでない。消して、使う側が Value() で取り出す", fn.Name.Name)
	}
	if fn.Recv == nil || !placed(c.Pkg, "domain") {
		return
	}
	obj, ok := c.TypesInfo.Defs[fn.Name].(*types.Func)
	if !ok {
		return
	}
	for result := range obj.Signature().Results().Variables() {
		if named, ok := types.Unalias(result.Type()).(*types.Named); ok && c.event(named) && !strings.HasSuffix(named.Obj().Name(), "Event") {
			c.Reportf(fn.Name.Pos(), "%s が返す業務イベント %s の名前が、Event で終わらない。何が起きたかの後に Event を付ける", fn.Name.Name, named.Obj().Name())
		}
	}
}
