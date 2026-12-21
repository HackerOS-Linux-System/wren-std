import "../testing" for Testing
import "../shell" for Shell

var t = Testing.new("shell")
t.test("quote") {
  t.assertEq(Shell.quote("a b"), "'a b'")
  t.assertEq(Shell.quote("it's"), "'it'\\''s'")
  t.assertEq(Shell.capture("printf \%s " + Shell.quote("x 'y' \"z\" $Q `w`")), "x 'y' \"z\" $Q `w`")
}
t.test("q jak string.format(\%q)") {
  t.assertEq(Shell.q("a\"b"), "\"a\\\"b\"")
  t.assertEq(Shell.q("l1\nl2"), "\"l1\\\nl2\"")
  t.assertEq(Shell.q("\x01" + "2"), "\"\\0012\"")
  t.assertEq(Shell.q("\x01x"), "\"\\1x\"")
  t.assertEq(Shell.q("zażółć"), "\"zażółć\"")
}
t.test("tekst po bajtach") {
  t.assertEq(Shell.slice("abcdef", 1, 4), "bcd")
  t.assertEq(Shell.rtrim("x \n\t"), "x")
  t.assertEq(Shell.trim("  x  "), "x")
  t.assertEq(Shell.lower("ABC-É"), "abc-É")
  t.assertEq(Shell.lines("a\nb\n"), ["a", "b"])
  t.assertEq(Shell.lines(""), [])
  t.assertEq(Shell.basename("/a/b/c.txt"), "c.txt")
}
t.test("run/system/capture/env") {
  t.assertTrue(Shell.run("true"))
  t.assertFalse(Shell.run("exit 3"))
  t.assertEq(Shell.system("exit 3"), 3)
  t.assertEq(Shell.capture("echo a; echo b"), "a\nb\n")
  t.assertEq(Shell.env("STD_BRAK_ZMIENNEJ", "fb"), "fb")
  t.assertTrue(Shell.has("sh"))
}
t.test("read/write") {
  var p = "/tmp/std-shell-test-%(Shell.capture("echo $$").trim())"
  t.assertTrue(Shell.write(p, "dane"))
  t.assertEq(Shell.read(p), "dane")
  t.assertNull(Shell.read("/tmp/nie-ma-takiego-pliku-std"))
  Shell.run("rm -f " + Shell.quote(p))
}
t.test("sh wypisuje polecenie i zwraca true; allowFail=false-return") {
  t.assertTrue(Shell.sh("true"))
  t.assertFalse(Shell.sh("exit 1", true))
}
t.done()
