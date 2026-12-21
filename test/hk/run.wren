import "../../hk" for Hk, HkError, HkNum, HkStr
import "../../hk_io" for HkFile
import "io" for File

var passed = 0
var failed = 0
var failures = []

var test = Fn.new {|name, fn|
  var f = Fiber.new(fn)
  f.try()
  if (f.error == null) {
    passed = passed + 1
    System.write(".")
  } else {
    failed = failed + 1
    failures.add("%(name): %(f.error)")
    System.write("F")
  }
}
var eq = Fn.new {|a, b|
  if (a != b) Fiber.abort("expected %(b), got %(a)")
}
var truthy = Fn.new {|v, msg|
  if (!v) Fiber.abort("not truthy: %(msg)")
}
var aborts = Fn.new {|fn|
  var f = Fiber.new(fn)
  f.try()
  return f.error
}

var SAMPLE = "! sample
[global]
-> name => Hacker Lang Parser Demo
-> version => 2.0
-> port => 8080
-> production => true
-> tags => [\"a\", \"b c\", 3]
-> database
--> host => localhost
--> port => 5432
-> label => ${global.name} v${global.version}

[deep]
-> a.b.c => 42
"

test.call("version") { eq.call(Hk.VERSION, "4.0.0") }

test.call("typed getters") {
  var c = Hk.parse(SAMPLE)
  eq.call(c.getString("global.name"), "Hacker Lang Parser Demo")
  eq.call(c.getNumber("global.port"), 8080)
  eq.call(c.getBool("global.production"), true)
  eq.call(c.getNumber("global.database.port"), 5432)
  eq.call(c.getNumber("global.missing", 7), 7)
  eq.call(c.get("deep.a.b.c"), 42)
}

test.call("arrays and indexes") {
  var c = Hk.parse(SAMPLE)
  eq.call(c.get("global.tags[1]"), "b c")
  eq.call(c.len("global.tags"), 3)
  eq.call(c.typeOf("global.tags"), "array")
  eq.call(c.get("global.tags[9]"), null)
}

test.call("keys keep file order") {
  var c = Hk.parse(SAMPLE)
  eq.call(c.keys("global").join(","), "name,version,port,production,tags,database,label")
  eq.call(c.sections.join(","), "global,deep")
}

test.call("path as list of keys") {
  var c = Hk.parse(SAMPLE)
  eq.call(c.get(["global", "database", "host"]), "localhost")
}

test.call("resolve interpolation") {
  var c = Hk.parse(SAMPLE, {"resolve": true})
  eq.call(c.getString("global.label"), "Hacker Lang Parser Demo v2")
}

test.call("env interpolation uses envLookup") {
  Hk.envLookup = Fn.new {|n| n == "HKT" ? "val" : null }
  var c = Hk.parse("[a]\n-> x => pre-${env:HKT}-${env:NOPE}-post\n", {"resolve": true})
  eq.call(c.getString("a.x"), "pre-val--post")
  Hk.envLookup = null
}

test.call("cyclic and invalid references") {
  var e = Hk.tryParse("[a]\n-> x => ${a.y}\n-> y => ${a.x}\n", {"resolve": true})
  truthy.call(e is HkError, "cycle")
  eq.call(e.kind, "cycle")
  e = Hk.tryParse("[a]\n-> x => ${a.nope}\n", {"resolve": true})
  eq.call(e.kind, "reference")
}

test.call("parse errors carry line, column and a rendered snippet") {
  var src = "[a]\n-> ok => 1\noops\n"
  var e = Hk.tryParse(src)
  eq.call(e.kind, "parse")
  eq.call(e.line, 3)
  eq.call(e.column, 1)
  truthy.call(e.render(src).contains("hint:"), "hint")
  truthy.call(e.display.startsWith("Parse error at line 3, column 1"), e.display)
}

test.call("abort carries an HkError") {
  var f = Fiber.new { Hk.parse("nope") }
  f.try()
  truthy.call(f.error is HkError, "HkError")
  eq.call(f.error.message, "Expected section header")
}

test.call("set / delete / clone") {
  var c = Hk.new()
  c.set("pkg.name", "demo").set("pkg.build.level", 3).set("pkg.on", true)
  eq.call(c.getNumber("pkg.build.level"), 3)
  var d = c.clone()
  eq.call(d.delete("pkg.on"), true)
  eq.call(d.delete("pkg.on"), false)
  eq.call(c.has("pkg.on"), true)
  c.set("pkg.tags", ["a", "b"])
  c.set("pkg.tags[2]", "c")
  eq.call(c.get("pkg.tags").join(","), "a,b,c")
  c.set("pkg.name", null)
  eq.call(c.has("pkg.name"), false)
}

test.call("set rejects bad values and top-level non-maps") {
  var c = Hk.new()
  truthy.call(aborts.call { c.set("a.x", 0 / 0) } is HkError, "nan")
  truthy.call(aborts.call { c.set("top", "x") } is HkError, "top level")
  eq.call(aborts.call { c.set("a.x", 1) }, null)
}

test.call("serialize round trip keeps order") {
  var c = Hk.parse(SAMPLE)
  var back = Hk.parse(c.serialize())
  eq.call(back.serialize(), c.serialize())
  eq.call(back.keys("global").join(","), c.keys("global").join(","))
}

test.call("encode / decode") {
  var text = Hk.encode({"s": {"k": 1.5, "t": ["a", "b c"], "z": true}})
  eq.call(text, "[s]\n- > k => 1.5\n- > t => [a, \"b c\"]\n- > z => true")
  var m = Hk.decode(text)
  eq.call(m["s"]["k"], 1.5)
  eq.call(m["s"]["t"][1], "b c")
}

test.call("f64 Display matches Rust") {
  eq.call(HkNum.display(0.1 + 0.2), "0.30000000000000004")
  eq.call(HkNum.display(1e21), "1000000000000000000000")
  eq.call(HkNum.display(0.0000001), "0.0000001")
  eq.call(HkNum.display(-0.5), "-0.5")
  eq.call(HkNum.display(123456.789), "123456.789")
  eq.call(HkNum.display(2), "2")
  eq.call(HkNum.display(-1392737355330737.25), "-1392737355330737.3")
}

test.call("Rust-only number literals") {
  var c = Hk.parse("[a]\n-> a => inf\n-> b => -Infinity\n-> c => .5\n-> d => 5.\n-> e => +1\n-> f => 5e-324\n")
  eq.call(c.getNumber("a.a"), 1 / 0)
  eq.call(c.getNumber("a.b"), -1 / 0)
  eq.call(c.getNumber("a.c"), 0.5)
  eq.call(c.getNumber("a.d"), 5)
  eq.call(c.getNumber("a.e"), 1)
  truthy.call(c.getNumber("a.f") > 0, "denormal")
}

test.call("lone double quote is a plain string") {
  eq.call(Hk.parse("[a]\n-> x => \"\n").getString("a.x"), "\"")
}

test.call("unicode whitespace is trimmed like Rust") {
  eq.call(Hk.parse("[a]\n-> x => \u00a0 hi \u3000\n").getString("a.x"), "hi")
}

test.call("multi-line arrays and nested arrays") {
  var c = Hk.parse("[a]\n-> g => [\n  [\"x\", \"y\"]\n  [1, 2]\n]\n")
  eq.call(c.get("a.g[0][1]"), "y")
  eq.call(c.get("a.g[1][0]"), 1)
}

test.call("file round trip") {
  var path = "hk_wren_test.tmp.hk"
  var c = Hk.new().set("p.name", "demo").set("p.n", 2)
  HkFile.write(c, path)
  var back = HkFile.parseFile(path)
  eq.call(back.getString("p.name"), "demo")
  eq.call(back.getNumber("p.n"), 2)
  File.delete(path)
  var missing = HkFile.tryParseFile("/definitely/not/here.hk")
  eq.call(missing.kind, "io")
}

System.print("\n%(passed) passed, %(failed) failed  (hk-parser %(Hk.VERSION) for Wren)")
for (f in failures) System.print("\nFAIL: %(f)")
if (failed > 0) Fiber.abort("tests failed")
