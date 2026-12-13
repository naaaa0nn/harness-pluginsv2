// 両検査が使う Go 構文の読み取り。対象 repository のコードは実行しない。
package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"os"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

type field struct {
	Line  int    `json:"line"`
	Value string `json:"value"`
	Raw   bool   `json:"raw"`
}

type testCase struct {
	Line   int              `json:"line"`
	Fields map[string]field `json:"fields"`
}

type testFunction struct {
	Name  string     `json:"name"`
	Line  int        `json:"line"`
	Cases []testCase `json:"cases"`
}

type testFile struct {
	Package  string         `json:"package"`
	Tests    []testFunction `json:"tests"`
	Comments map[int]string `json:"comments"`
}

func readFile(path string) (testFile, error) {
	var result testFile
	source, err := os.ReadFile(path)
	if err != nil {
		return result, err
	}
	files := token.NewFileSet()
	file, err := parser.ParseFile(files, path, source, parser.ParseComments)
	if err != nil {
		return result, err
	}
	result.Package = file.Name.Name
	result.Comments = make(map[int]string)
	for _, group := range file.Comments {
		for _, comment := range group.List {
			pos := files.PositionFor(comment.Pos(), false)
			lineStart := pos.Offset - pos.Column + 1
			if strings.HasPrefix(comment.Text, "//") &&
				len(bytes.TrimSpace(source[lineStart:pos.Offset])) == 0 {
				result.Comments[pos.Line] = comment.Text
			}
		}
	}
	testingName := ""
	for _, imp := range file.Imports {
		if imp.Path.Value == `"testing"` || imp.Path.Value == "`testing`" {
			testingName = "testing"
			if imp.Name != nil {
				testingName = imp.Name.Name
			}
		}
	}
	for _, decl := range file.Decls {
		fn, ok := decl.(*ast.FuncDecl)
		if !ok || !isTest(fn, testingName) {
			continue
		}
		result.Tests = append(result.Tests, testFunction{
			Name:  fn.Name.Name,
			Line:  files.PositionFor(fn.Pos(), false).Line,
			Cases: testCases(files, fn),
		})
	}
	return result, nil
}

func isTest(fn *ast.FuncDecl, testingName string) bool {
	name := fn.Name.Name
	if fn.Recv != nil || fn.Body == nil || fn.Type.Results != nil || fn.Type.TypeParams != nil ||
		testingName == "" || !strings.HasPrefix(name, "Test") || name == "TestMain" {
		return false
	}
	first, _ := utf8.DecodeRuneInString(name[len("Test"):])
	if unicode.IsLower(first) || len(fn.Type.Params.List) != 1 {
		return false
	}
	arg := fn.Type.Params.List[0]
	pointer, ok := arg.Type.(*ast.StarExpr)
	if !ok || len(arg.Names) > 1 {
		return false
	}
	if testingName == "." {
		return isIdent(pointer.X, "T")
	}
	selector, ok := pointer.X.(*ast.SelectorExpr)
	return ok && selector.Sel.Name == "T" && isIdent(selector.X, testingName)
}

func isIdent(expr ast.Expr, name string) bool {
	ident, ok := expr.(*ast.Ident)
	return ok && ident.Name == name
}

func testCases(files *token.FileSet, fn *ast.FuncDecl) []testCase {
	params := fn.Type.Params.List[0].Names
	if len(params) == 0 || params[0].Obj == nil {
		return nil
	}
	var cases []testCase
	seen := make(map[*ast.CompositeLit]bool)
	ast.Inspect(fn.Body, func(node ast.Node) bool {
		switch node := node.(type) {
		case *ast.FuncLit:
			return false
		case *ast.RangeStmt:
			table := caseTableLiteral(node.X)
			row, ok := node.Value.(*ast.Ident)
			if table != nil && !seen[table] && ok && row.Obj != nil &&
				isCaseTable(table) && runsCase(node.Body, params[0].Obj, row.Obj) {
				cases = append(cases, readCases(files, table)...)
				seen[table] = true
			}
		}
		return true
	})
	return cases
}

// range が直接使うリテラルか、変数を宣言したときのリテラルを読む。
func caseTableLiteral(expr ast.Expr) *ast.CompositeLit {
	expr = ast.Unparen(expr)
	if variable, ok := expr.(*ast.Ident); ok && variable.Obj != nil {
		switch decl := variable.Obj.Decl.(type) {
		case *ast.AssignStmt:
			if len(decl.Lhs) == 1 && len(decl.Rhs) == 1 {
				expr = ast.Unparen(decl.Rhs[0])
			}
		case *ast.ValueSpec:
			if len(decl.Names) == 1 && len(decl.Values) == 1 {
				expr = ast.Unparen(decl.Values[0])
			}
		}
	}
	table, _ := expr.(*ast.CompositeLit)
	return table
}

func runsCase(body *ast.BlockStmt, test, row *ast.Object) bool {
	found := false
	ast.Inspect(body, func(node ast.Node) bool {
		if _, nested := node.(*ast.FuncLit); nested || found {
			return false
		}
		call, ok := node.(*ast.CallExpr)
		if !ok || len(call.Args) != 2 {
			return true
		}
		method, ok := call.Fun.(*ast.SelectorExpr)
		if ok && method.Sel.Name == "Run" && refersTo(method.X, test) {
			found = caseNameUsesRow(call.Args[0], row)
		}
		return !found
	})
	return found
}

func caseNameUsesRow(name ast.Expr, row *ast.Object) bool {
	id, title := false, false
	ast.Inspect(name, func(node ast.Node) bool {
		if _, nested := node.(*ast.FuncLit); nested {
			return false
		}
		if field, ok := node.(*ast.SelectorExpr); ok && refersTo(field.X, row) {
			id = id || field.Sel.Name == "id"
			title = title || field.Sel.Name == "name"
		}
		return !(id && title)
	})
	return id && title
}

func refersTo(expr ast.Expr, object *ast.Object) bool {
	ident, ok := ast.Unparen(expr).(*ast.Ident)
	return ok && ident.Obj == object
}

func isCaseTable(literal *ast.CompositeLit) bool {
	slice, ok := literal.Type.(*ast.ArrayType)
	if !ok || slice.Len != nil {
		return false
	}
	row, ok := slice.Elt.(*ast.StructType)
	if !ok {
		return false
	}
	names := make(map[string]bool)
	for _, member := range row.Fields.List {
		if isIdent(member.Type, "string") {
			for _, name := range member.Names {
				names[name.Name] = true
			}
		}
	}
	return names["id"] && names["name"] && names["description"]
}

func readCases(files *token.FileSet, table *ast.CompositeLit) []testCase {
	var cases []testCase
	for _, element := range table.Elts {
		if indexed, ok := element.(*ast.KeyValueExpr); ok {
			element = indexed.Value
		}
		c := testCase{Line: files.PositionFor(element.Pos(), false).Line, Fields: make(map[string]field)}
		cases = append(cases, c)
		row, ok := element.(*ast.CompositeLit)
		if !ok {
			continue
		}
		for _, entry := range row.Elts {
			pair, ok := entry.(*ast.KeyValueExpr)
			if !ok {
				continue
			}
			key, ok := pair.Key.(*ast.Ident)
			if !ok || key.Name != "id" && key.Name != "name" && key.Name != "description" {
				continue
			}
			literal, ok := pair.Value.(*ast.BasicLit)
			if !ok || literal.Kind != token.STRING {
				continue
			}
			value, err := strconv.Unquote(literal.Value)
			if err != nil {
				continue
			}
			c.Fields[key.Name] = field{
				Line:  files.PositionFor(pair.Pos(), false).Line,
				Value: value,
				Raw:   strings.HasPrefix(literal.Value, "`"),
			}
		}
	}
	return cases
}

func run() error {
	var paths []string
	if err := json.NewDecoder(os.Stdin).Decode(&paths); err != nil {
		return err
	}
	results := make([]testFile, 0, len(paths))
	for _, path := range paths {
		file, err := readFile(path)
		if err != nil {
			return err
		}
		results = append(results, file)
	}
	return json.NewEncoder(os.Stdout).Encode(results)
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
