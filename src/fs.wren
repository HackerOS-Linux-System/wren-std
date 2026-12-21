import "io" for File, Directory
import "./sys" for Sys
import "./path" for Path

class Fs {
  static exists(path) { File.exists(path) || Directory.exists(path) }
  static isFile(path) { File.exists(path) }
  static isDir(path) { Directory.exists(path) }
  static isLink(path) { Sys.call(["test", "-L", path]) == 0 }

  // Cały plik jako tekst; abortuje (Fiber.abort) gdy nie można odczytać.
  static read(path) { File.read(path) }

  static tryRead(path) {
    var f = Fiber.new { File.read(path) }
    var text = f.try()
    return f.error == null ? text : null
  }

  // Linie pliku bez końcowego "\n" (i bez pustej linii po nim).
  static readLines(path) {
    var text = read(path)
    var lines = text.split("\n")
    if (lines.count > 0 && lines[-1] == "") lines.removeAt(-1)
    return lines
  }

  // Zapisuje (nadpisuje) plik; false gdy się nie udało.
  static write(path, text) {
    var f = Fiber.new { File.create(path) {|file| file.writeBytes(text) } }
    f.try()
    return f.error == null
  }

  static append(path, text) {
    var old = exists(path) ? tryRead(path) : ""
    if (old == null) return false
    return write(path, old + text)
  }

  static touch(path) {
    if (exists(path)) return true
    return write(path, "")
  }

  // mkdir -p
  static mkdirp(path) { Sys.call(["mkdir", "-p", path]) == 0 }

  static remove(path) { Sys.call(["rm", "-f", path]) == 0 }

  // rm -rf z zabezpieczeniem przed "/", "" i samym katalogiem domowym.
  static removeAll(path) {
    var p = Path.normalize(path)
    if (p == "" || p == "/" || p == "." || p == ".." || p == Sys.getenv("HOME")) {
      Fiber.abort("Fs.removeAll: odmawiam usunięcia '%(path)'")
    }
    return Sys.call(["rm", "-rf", "--", p]) == 0
  }

  // cp -a (kopiuje też katalogi rekurencyjnie, zachowuje tryby)
  static copy(from, to) { Sys.call(["cp", "-a", "--", from, to]) == 0 }
  static move(from, to) { Sys.call(["mv", "--", from, to]) == 0 }
  static symlink(target, link) { Sys.call(["ln", "-sfn", "--", target, link]) == 0 }
  static chmodX(path) { Sys.call(["chmod", "+x", "--", path]) == 0 }

  // Nazwy wpisów katalogu (posortowane), bez "." i "..".
  static list(dir) {
    var names = Directory.list(dir)
    names.sort {|a, b| lessThan_(a, b) }
    return names
  }

  // Porządek bajtowy (Wren nie ma `<` dla String).
  static lessThan_(a, b) {
    var x = a.bytes
    var y = b.bytes
    var n = x.count < y.count ? x.count : y.count
    for (i in 0...n) {
      if (x[i] != y[i]) return x[i] < y[i]
    }
    return x.count < y.count
  }

  static size(path) { File.size(path) }
  static realpath(path) { File.realPath(path) }

  // Szuka pliku `name` w katalogu `dir` i wyżej; zwraca ścieżkę albo null.
  static findUp(name, dir) {
    var d = Path.resolve(dir)
    while (true) {
      var candidate = Path.join(d, name)
      if (exists(candidate)) return candidate
      var parent = Path.dirname(d)
      if (parent == d) return null
      d = parent
    }
  }

  // Prywatny katalog tymczasowy (0700); wołający sprząta przez removeAll.
  static tempDir() { Sys.mkdtemp("/tmp/wrenstd.XXXXXXXX") }
}
