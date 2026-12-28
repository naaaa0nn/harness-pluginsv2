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

// closedInterface は、封じた interface かを見る。
// ほかの package の公開していない interface は、protobuf の oneof のように、未設定の nil に意味があるので外す。
func (c *checker) closedInterface(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	if !ok || !c.own(named) || !named.Obj().Exported() && named.Obj().Pkg() != c.Pkg {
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

// variant は、値の型が、同じ package の封じた interface を満たすかを見る。
func (c *checker) variant(named *types.Named) bool {
	if types.IsInterface(named) {
		return false
	}
	scope := named.Obj().Pkg().Scope()
	for _, name := range scope.Names() {
		tn, ok := scope.Lookup(name).(*types.TypeName)
		if ok && c.closedInterface(tn.Type()) && types.AssignableTo(named, sameArguments(tn.Type(), named)) {
			return true
		}
	}
	return false
}

// sameArguments は、型引数を持つ interface を、variant と同じ型引数で具体化する。
func sameArguments(iface types.Type, variant *types.Named) types.Type {
	generic, ok := iface.(*types.Named)
	if !ok || variant.TypeArgs().Len() == 0 || generic.TypeParams().Len() != variant.TypeArgs().Len() {
		return iface
	}
	instance, err := types.Instantiate(nil, generic, slices.Collect(variant.TypeArgs().Types()), false)
	if err != nil {
		return iface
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
