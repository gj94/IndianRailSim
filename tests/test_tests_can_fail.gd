extends RefCounted
## A test must be able to fail. `return x or "why not"` cannot: in GDScript `or` always gives true or
## false, so the text becomes true and the runner counts a pass (108 last lines did this until 29
## December 2026). Write `return true if x else "why not"`. This reads every file in tests/ and names
## each `or` / `and` with a text behind it: a literal, `str(...)`, or a variable that holds a text.
const TELLS := ["contains", "containsn", "begins_with", "ends_with", "is_empty", "match", "matchn", "is_valid_int", "is_valid_float"]

var _words := RegEx.create_from_string("\"\"\"[\\s\\S]*?\"\"\"|\"(?:\\\\[\\s\\S]|[^\"\\\\])*\"|'(?:\\\\[\\s\\S]|[^'\\\\])*'|#[^\\n]*")
var _joins := RegEx.create_from_string("(?:\\b(?:or|and)\\b|\\|\\||&&)[\\s\\\\]*")
var _names := RegEx.create_from_string("\\b(\\w+)\\s*(?::=\\s*(?:\"\"|str\\()|:\\s*String\\b)")
var _asks := RegEx.create_from_string("[=!<>]=|<|>|^not\\b|^!|\\bin\\b|\\bis\\b")

## The file without comments and with every text empty; its lines stay where they are.
func _bare(source: String) -> String:
	var out := PackedStringArray()
	var from := 0
	for found: RegExMatch in _words.search_all(source):
		out.append(source.substr(from, found.get_start() - from))
		var word := found.get_string()
		if word[0] != "#": out.append("\"\"" + "\n".repeat(word.count("\n")))
		from = found.get_end()
	out.append(source.substr(from))
	return "".join(out)

## What stands at `from` up to the next join or the end of the expression, what is inside brackets left out.
func _operand(bare: String, from: int) -> String:
	var out := ""
	var depth := 0
	var i := from
	while i < bare.length():
		var c := bare[i]
		if c in ")]}":
			if depth == 0: break
			depth -= 1
		if depth == 0:
			if c in ",;:" or c == "\n" and not out.ends_with("\\"): break
			if c == " " and _ends(bare.substr(i + 1, 5)): break
			out += c
		if c in "([{": depth += 1
		i += 1
	return out.strip_edges()

func _ends(next: String) -> bool:
	return next.begins_with("or ") or next.begins_with("and ") or next.begins_with("if ") or next.begins_with("else ") or next.begins_with("||") or next.begins_with("&&")

func _is_text(operand: String, names: Dictionary) -> bool:
	if _asks.search(operand) != null: return false
	if names.has(operand): return true
	if operand.begins_with("\"\"") or operand.begins_with("str()"):
		for tell: String in TELLS:
			if operand.ends_with("." + tell + "()"): return false
		return true
	return false

## The lines of a script where a text stands behind `or` or `and`.
func _faults(source: String) -> Array:
	var bare := _bare(source)
	var names := {}
	for found: RegExMatch in _names.search_all(bare): names[found.get_string(1)] = true
	var lines := []
	for join: RegExMatch in _joins.search_all(bare):
		var at := join.get_end()
		var text := false
		while true:
			var operand := _operand(bare, at)
			text = _is_text(operand, names)
			if text or not operand.begins_with("("): break
			at += 1      # a text in brackets of its own
			while at < bare.length() and bare[at] in " \t\n": at += 1
			if operand != "()": break
		if text: lines.append(bare.count("\n", 0, join.get_start()) + 1 if join.get_start() > 0 else 1)
	return lines

func test_the_fault_is_known_in_all_its_forms():
	for bad: String in [
		"return x or \"why\"", "return x == 1 or \"%d of %d\" % [a, b]", "return _done(x or \"why\")", "return _end(a and b or \", \".join(wrong))",
		"return x or str(found)", "return x or \"at \" + str(y)", "return (x and y) or (\"why %s\" % y)", "return x or \\\n\t\t\"why\"",
		"return _done(x or\n\t\t\"why\")", "var result: Variant = x or \"why\"", "return x || \"why\"", "return x and \"why\"",
		"var bad := \"\"\nreturn bad.is_empty() or bad", "var why: String = f()\nreturn x or why", "return x or 'why'",
	]:
		if _faults(bad).is_empty(): return "not found: " + bad
	for good: String in [
		"return true if x else \"why\"", "return x or \"a\" in b", "return x or \"a\" == b", "return x or str(b) != \"a\"", "return x or str(b).begins_with(\"a\")",
		"if x or str(a).is_empty(): return \"why\"", "return x or y # or \"why\"", "print(\"this or \", \"that\")", "return x or (\"a\" in b and c)",
		"var bad := \"\"\nreturn x or bad == \"\"", "return x or f(\"a\")", "return x or b[\"a\"]",
	]:
		if not _faults(good).is_empty(): return "wrongly found: " + good
	return true

func test_no_test_gives_back_a_text_behind_an_or():
	var bad := PackedStringArray()
	var read := 0
	for file: String in DirAccess.get_files_at("res://tests"):
		if not file.ends_with(".gd"): continue
		read += 1
		for line: int in _faults(FileAccess.get_file_as_string("res://tests/" + file)): bad.append("%s:%d" % [file, line])
	if read < 400: return "only %d files read" % read
	return true if bad.is_empty() else "%d lines that cannot fail (write `true if x else \"why not\"`): %s" % [bad.size(), ", ".join(bad)]
