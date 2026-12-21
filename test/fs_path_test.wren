import "../testing" for Testing
import "../fs" for Fs
import "../path" for Path

var t = Testing.new("fs+path")
t.test("Path") {
  t.assertEq(Path.join("a", "b"), "a/b")
  t.assertEq(Path.join("a/", "b"), "a/b")
  t.assertEq(Path.join("a", "/b"), "/b")
  t.assertEq(Path.join(["a", "b", "c"]), "a/b/c")
  t.assertEq(Path.normalize("/a/./b/../c//"), "/a/c")
  t.assertEq(Path.normalize("../a/.."), "..")
  t.assertEq(Path.dirname("/x/y/z"), "/x/y")
  t.assertEq(Path.dirname("z"), ".")
  t.assertEq(Path.dirname("/z"), "/")
  t.assertEq(Path.basename("/x/y/z.wren", ".wren"), "z")
  t.assertEq(Path.ext("a/b.tar.gz"), ".gz")
  t.assertEq(Path.ext(".bashrc"), "")
  t.assertEq(Path.stem("a/b.wren"), "b")
  t.assertTrue(Path.isAbsolute("/x"))
  t.assertFalse(Path.isAbsolute("x"))
}
t.test("Fs: zapis, odczyt, linie, lista, kopiowanie, usuwanie") {
  var d = Fs.tempDir()
  t.assertTrue(Fs.mkdirp(d + "/a/b"))
  t.assertTrue(Fs.write(d + "/a/b/f.txt", "1\n2\n"))
  t.assertTrue(Fs.append(d + "/a/b/f.txt", "3\n"))
  t.assertEq(Fs.readLines(d + "/a/b/f.txt"), ["1", "2", "3"])
  t.assertEq(Fs.list(d + "/a"), ["b"])
  t.assertTrue(Fs.copy(d + "/a", d + "/c"))
  t.assertEq(Fs.list(d), ["a", "c"])
  t.assertNull(Fs.tryRead(d + "/nie-ma"))
  t.assertEq(Fs.findUp("f.txt", d + "/a/b"), d + "/a/b/f.txt")
  t.assertTrue(Fs.removeAll(d))
  t.assertFalse(Fs.exists(d))
}
t.test("Fs.removeAll odmawia niebezpiecznych ścieżek") {
  t.assertAborts(Fn.new { Fs.removeAll("/") }, "odmawiam")
  t.assertAborts(Fn.new { Fs.removeAll("") }, "odmawiam")
}
t.done()
