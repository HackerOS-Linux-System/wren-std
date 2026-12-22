import "../testing" for Testing
import "../hpm" for Hpm
import "../fs" for Fs
import "../sys" for Sys

var t = Testing.new("hpm")

t.test("parseSource: całe repo i katalogi (GitHub, GitLab, Gitea)") {
  var whole = Hpm.parseSource("https://github.com/o/r")
  t.assertEq(whole, {"repo": "https://github.com/o/r", "branch": "", "path": ""})
  var dir = Hpm.parseSource("https://github.com/o/packaging/tree/main/cosmic/")
  t.assertEq(dir, {"repo": "https://github.com/o/packaging", "branch": "main", "path": "cosmic"})
  var lab = Hpm.parseSource("https://gitlab.com/o/r/-/tree/dev/a/b")
  t.assertEq(lab, {"repo": "https://gitlab.com/o/r", "branch": "dev", "path": "a/b"})
  var tea = Hpm.parseSource("https://codeberg.org/o/r/src/branch/main/x?tab=1")
  t.assertEq(tea, {"repo": "https://codeberg.org/o/r", "branch": "main", "path": "x"})
  t.assertEq(Hpm.parseSource("https://github.com/tree/repo")["path"], "")
  t.assertEq(Hpm.parseSource("git@github.com:o/r.git")["repo"], "git@github.com:o/r.git")
}

t.test("indeks z pliku file://") {
  var d = Fs.tempDir()
  Fs.write(d + "/index.json", "{\"packages\": {\"b\": \"https://github.com/o/r/tree/main/b\", \"a\": \"https://github.com/o/a\"}}")
  Sys.setenv("HPM_REPO_JSON_URL", "file://" + d + "/index.json")
  t.assertEq(Hpm.packages, ["a", "b"])
  t.assertEq(Hpm.source("b")["path"], "b")
  t.assertNull(Hpm.source("nie-ma"))
  Fs.write(d + "/index.json", "{zepsute")
  t.assertNull(Hpm.index)
  Sys.unsetenv("HPM_REPO_JSON_URL")
  Fs.removeAll(d)
}

t.test("stan instalacji ze store") {
  var d = Fs.tempDir()
  var old = Sys.getenv("HOME")
  Sys.setenv("HOME", d)
  t.assertEq(Hpm.installed, {})
  Fs.mkdirp(Hpm.storeDir + "/wren/0.10.0")
  Fs.mkdirp(Hpm.storeDir + "/wren/0.9.0")
  Fs.write(Hpm.storeDir + "/wren/current.hpm-marker", "0.10.0\n")
  t.assertEq(Hpm.installed, {"wren": "0.10.0"})
  t.assertEq(Hpm.versions("wren"), ["0.9.0", "0.10.0"])
  t.assertTrue(Hpm.satisfies("wren", ">=0.10"))
  t.assertEq(Hpm.installPath("wren"), Hpm.storeDir + "/wren/0.10.0")
  t.assertFalse(Hpm.isInstalled("dirt"))
  Sys.setenv("HOME", old)
  Fs.removeAll(d)
}

t.test("argumenty trafiają do hpm bez powłoki; kody błędów i kolory") {
  var d = Fs.tempDir()
  var fake = d + "/hpm"
  Fs.write(fake, "#!/bin/sh\nprintf '\\033[31m\%s\\033[0m;' \"$@\"\nprintf '\%s ' \"$@\" >> \"" + d + "/log\"\n[ \"$1\" != remove ]\n")
  Fs.chmodX(fake)
  Sys.setenv("HPM_BIN", fake)
  t.assertTrue(Hpm.available)
  t.assertEq(Hpm.capture(["search", "a b"]), "search;a b;")
  t.assertTrue(Hpm.install(["x@1.0", "y"], {"release": true}))
  t.assertFalse(Hpm.remove("x"))
  t.assertContains(Fs.read(d + "/log"), "install x@1.0 y --release")
  t.assertAborts(Fn.new { Hpm.install("--release") }, "niepoprawny argument")
  t.assertAborts(Fn.new { Hpm.currentVersion("../etc") }, "niepoprawna nazwa")
  Sys.unsetenv("HPM_BIN")
  Fs.removeAll(d)
}

t.done()
