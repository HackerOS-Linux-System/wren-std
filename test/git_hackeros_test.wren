import "../testing" for Testing
import "../git" for Git
import "../fs" for Fs
import "../sys" for Sys
import "../shell" for Shell
import "../hackeros" for HackerOS

var t = Testing.new("git+hackeros")
t.test("Git na lokalnym repozytorium") {
  var d = Fs.tempDir()
  var src = d + "/src"
  Fs.mkdirp(src)
  var g = Fn.new {|args| Sys.call(["git", "-C", src, "-c", "user.email=t@t", "-c", "user.name=t"] + args) }
  t.assertEq(g.call(["init", "-q"]), 0)
  Fs.write(src + "/a.txt", "1")
  g.call(["add", "."])
  g.call(["commit", "-q", "-m", "one"])
  g.call(["tag", "v1.0.0"])
  Fs.write(src + "/a.txt", "2")
  g.call(["commit", "-qam", "two"])
  g.call(["tag", "v1.1.0"])
  var tags = Git.tags(src)
  tags.sort {|a, b| a.bytes[3] < b.bytes[3] }
  t.assertEq(tags, ["v1.0.0", "v1.1.0"])
  t.assertTrue(Git.remoteSha(src, "v1.0.0") != null)
  t.assertNull(Git.remoteSha(src, "nie-ma"))
  t.assertTrue(Git.clone(src, d + "/dst"))
  t.assertTrue(Git.isRepo(d + "/dst"))
  t.assertTrue(Git.checkout(d + "/dst", "v1.0.0"))
  t.assertEq(Fs.read(d + "/dst/a.txt"), "1")
  t.assertEq(Git.head(d + "/dst"), Git.remoteSha(src, "v1.0.0"))
  t.assertEq(Git.resolve(d + "/dst", "v1.1.0"), Git.remoteSha(src, "v1.1.0"))
  t.assertFalse(Git.checkout(d + "/dst", "nie-ma"))
  t.assertFalse(Git.isRepo(d))
  Fs.removeAll(d)
}
t.test("HackerOS.setToken podmienia istniejący token albo dopisuje [auth]") {
  var d = Fs.tempDir()
  Fs.write(d + "/c.hk", "[auth]\n-> user => me\n-> token => STARY\n-> x => 1\n")
  HackerOS.setToken(d + "/c.hk", "NOWY")
  t.assertEq(Fs.read(d + "/c.hk"), "[auth]\n-> user => me\n-> token => NOWY\n-> x => 1\n")
  Fs.write(d + "/d.hk", "[a]\n-> k => v\n")
  HackerOS.setToken(d + "/d.hk", "T")
  t.assertEq(Fs.read(d + "/d.hk"), "[a]\n-> k => v\n\n[auth]\n-> token => T\n")
  Fs.removeAll(d)
}
t.test("HackerOS.buildTarget domyślnie all; forkyLink") {
  t.assertEq(HackerOS.buildTarget(), "all")
  t.assertContains(HackerOS.forkyLink, "debootstrap/scripts/forky")
}
t.done()
