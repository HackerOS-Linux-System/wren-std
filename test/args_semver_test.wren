import "../testing" for Testing
import "../args" for Args
import "../semver" for Semver

var t = Testing.new("args+semver")
var spec = {"flags": ["verbose", "default"], "options": ["output", "edition"], "short": {"v": "verbose", "o": "output"}}
t.test("Args: flagi, opcje, skróty, pozycyjne, --") {
  var a = Args.parse(["--verbose", "--output=x", "--edition", "blue", "-v", "file", "--", "--default"], spec)
  t.assertNull(a.error)
  t.assertTrue(a.flag("verbose"))
  t.assertFalse(a.flag("default"))
  t.assertEq(a.option("output"), "x")
  t.assertEq(a.option("edition"), "blue")
  t.assertEq(a.positionals, ["file", "--default"])
  var b = Args.parse(["-ovalue", "-vo", "y"], spec)
  t.assertEq(b.option("output"), "y")
  t.assertEq(b.option("zz", "d"), "d")
}
t.test("Args: błędy") {
  t.assertEq(Args.parse(["--nope"], spec).error, "nieznana opcja --nope")
  t.assertEq(Args.parse(["--output"], spec).error, "opcja --output wymaga wartości")
  t.assertEq(Args.parse(["--verbose=1"], spec).error, "opcja --verbose nie przyjmuje wartości")
  var u = Args.parse(["--x=1", "--y"], {"allowUnknown": true})
  t.assertNull(u.error)
  t.assertEq(u.option("x"), "1")
  t.assertEq(u.unknown, ["--x=1", "--y"])
}
t.test("Semver: porównanie") {
  t.assertEq(Semver.compare("1.2.0", "1.10.0"), -1)
  t.assertEq(Semver.compare("v2.0.0", "2"), 0)
  t.assertEq(Semver.compare("1.0.0-alpha", "1.0.0"), -1)
  t.assertEq(Semver.compare("1.0.0-alpha.2", "1.0.0-alpha.10"), -1)
  t.assertEq(Semver.compare("1.0.0-alpha", "1.0.0-1"), 1)
  t.assertEq(Semver.compare("1.0.0+a", "1.0.0+b"), 0)
  t.assertTrue(Semver.valid("1.2.3-rc.1+x"))
  t.assertFalse(Semver.valid("abc"))
  t.assertEq(Semver.sort(["1.10.0", "1.2.0", "1.9.9"]), ["1.2.0", "1.9.9", "1.10.0"])
  t.assertEq(Semver.latest(["1.0.0", "v1.10.0", "1.9.9", "2.0.0-rc.1"]), "v1.10.0")
}
t.test("Semver: zakresy") {
  t.assertTrue(Semver.satisfies("1.4.2", "^1.2.0"))
  t.assertFalse(Semver.satisfies("2.0.0", "^1.2.0"))
  t.assertTrue(Semver.satisfies("0.2.5", "^0.2.1"))
  t.assertFalse(Semver.satisfies("0.3.0", "^0.2.1"))
  t.assertTrue(Semver.satisfies("1.2.9", "~1.2.3"))
  t.assertFalse(Semver.satisfies("1.3.0", "~1.2.3"))
  t.assertTrue(Semver.satisfies("1.5.0", ">=1.0.0 <2.0.0"))
  t.assertFalse(Semver.satisfies("2.0.0", ">=1.0.0 <2.0.0"))
  t.assertTrue(Semver.satisfies("1.0.0", "<1.0.0 || =1.0.0"))
  t.assertTrue(Semver.satisfies("3.0.0", ">= 2.0.0"))
  t.assertTrue(Semver.satisfies("9.9.9", "*"))
  t.assertAborts(Fn.new { Semver.satisfies("1.0.0", ">=x.y") }, "niepoprawny zakres")
}
t.done()
