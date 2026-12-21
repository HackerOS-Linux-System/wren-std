import "../testing" for Testing
import "../sys" for Sys
import "../fs" for Fs
import "io" for File
import "os" for Process
import "../path" for Path

var t = Testing.new("sys")
t.test("run: kod wyjścia i capture") {
  var r = Sys.run(["sh", "-c", "echo out; echo err >&2; exit 7"], 0, true, true)
  t.assertEq(r, [7, "out\n"])
}
t.test("run: argumenty ze spacjami i cudzysłowami nie są interpretowane") {
  var r = Sys.run(["printf", "\%s", "a b 'c' \"d\" $HOME"], 0, true, true)
  t.assertEq(r[1], "a b 'c' \"d\" $HOME")
}
t.test("run: timeout daje 124") {
  t.assertEq(Sys.run(["sleep", "5"], 1, false, true)[0], 124)
}
t.test("call: śmierć od sygnału to 128+n; brak programu to 127") {
  t.assertEq(Sys.call(["sh", "-c", "kill -9 $$"]), 137)
  t.assertEq(Sys.call(["zz-nie-ma-takiego-programu"]), 127)
}
t.test("setenv/unsetenv wpływają na dzieci i getenv") {
  Sys.setenv("STD_T1", "wartość z spacją")
  t.assertEq(Sys.getenv("STD_T1"), "wartość z spacją")
  t.assertEq(Sys.run(["sh", "-c", "printf \%s \"$STD_T1\""], 0, true, true)[1], "wartość z spacją")
  Sys.unsetenv("STD_T1")
  t.assertNull(Sys.getenv("STD_T1"))
  t.assertEq(Sys.run(["sh", "-c", "printf \%s \"${STD_T1-unset}\""], 0, true, true)[1], "unset")
}
t.test("getenv: zła nazwa jest odrzucana (brak wstrzykiwania)") {
  t.assertAborts(Fn.new { Sys.getenv("A;rm -rf /") }, "niepoprawna nazwa")
  t.assertEq(Sys.getenv("STD_NIE_USTAWIONA", "dflt"), "dflt")
}
t.test("which / isExecutable / uid") {
  t.assertTrue(Sys.which("sh") != null)
  t.assertNull(Sys.which("zz-nie-ma"))
  t.assertTrue(Sys.isExecutable("/bin/sh"))
  t.assertFalse(Sys.isExecutable("/tmp"))
  t.assertTrue(Sys.uid() >= 0)
}
t.test("mkdtemp / chmod / fileMode") {
  var d = Sys.mkdtemp("/tmp/std-test.XXXXXX")
  Sys.chmod(d, 448)
  t.assertEq(Sys.fileMode(d), 448)
  Sys.chmod(d, 493)
  t.assertEq(Sys.fileMode(d), 493)
  t.assertEq(Sys.fileMode(d + "/nie-ma"), -1)
  Fs.removeAll(d)
}
t.test("spawn / poll / wait / kill") {
  var d = Sys.mkdtemp("/tmp/std-test.XXXXXX")
  var pid = Sys.spawn(["sh", "-c", "echo w-tle; exit 5"], d + "/log")
  t.assertEq(Sys.wait(pid), 5)
  t.assertEq(File.read(d + "/log"), "w-tle\n")
  t.assertEq(Sys.poll(pid), 5)
  var long = Sys.spawn(["sleep", "30"], null)
  t.assertEq(Sys.poll(long), -1)
  t.assertTrue(Sys.kill(long, 15))
  t.assertEq(Sys.wait(long), 143)
  Fs.removeAll(d)
}
t.test("out i err piszą na właściwe strumienie") {
  // skrypt pomocniczy w katalogu z wren_modules/std -> korzeń tego repozytorium
  var root = Path.dirname(Path.dirname(File.realPath(Process.allArguments[1])))
  var d = Sys.mkdtemp("/tmp/std-test.XXXXXX")
  Fs.mkdirp(d + "/wren_modules")
  Fs.symlink(root, d + "/wren_modules/std")
  Fs.write(d + "/p.wren", "import \"std/sys\" for Sys\nSys.out(\"na-stdout\")\nSys.err(\"na-stderr\")\n")
  var r = Sys.run([Sys.selfExe(), d + "/p.wren"], 0, true, true)
  t.assertEq(r, [0, "na-stdout"])
  Fs.removeAll(d)
}
t.test("selfExe wskazuje działający runner") {
  t.assertTrue(Sys.isExecutable(Sys.selfExe()))
}
t.done()
