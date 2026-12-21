import "io" for File, Stdin, Stdout, Stderr
import "./sys" for Sys

class Shell {
  // odpowiednik os.execute: kod wyjścia
  static system(cmd) { Sys.call(["/bin/sh", "-c", cmd]) }

  // odpowiednik io.popen(cmd):read("*a")
  static capture(cmd) { Sys.run(["/bin/sh", "-c", cmd], 0, true, false)[1] }

  // odpowiednik os.getenv: String albo null
  static getenv(name) { Sys.getenv(name) }
  static env(name, fallback) {
    var v = Sys.getenv(name)
    return v == null ? fallback : v
  }

  static exit(code) { Sys.exit(code) }

  static eprint(text) { Sys.err(text) }
  static err(text) { Sys.err(text) }

  static die(text) {
    Sys.err(text)
    Sys.exit(1)
  }

  // odpowiednik io.read("*l"): String albo null (EOF)
  static readLine() {
    Stdout.flush()
    var fiber = Fiber.new { Stdin.readLine() }
    var line = fiber.try()
    return fiber.error == null ? line : null
  }

  // wypisuje bez nowej linii i od razu pokazuje (pytania do użytkownika)
  static prompt(text) {
    System.write(text)
    Stdout.flush()
  }

  static run(cmd) { system(cmd) == 0 }

  // true, gdy polecenie `name` jest w PATH
  static has(name) { Sys.which(name) != null }

  // ── sh(): wypisz "+ polecenie", uruchom, przerwij przy błędzie ──
  static sh(cmd) { shWith(cmd, false, "Błąd", "Ostrzeżenie", "polecenie nie powiodło się", "kontynuuję") }
  static sh(cmd, allowFail) { shWith(cmd, allowFail, "Błąd", "Ostrzeżenie", "polecenie nie powiodło się", "kontynuuję") }
  // wariant bez polskich znaków (atomic / container / cybersecurity-default)
  static shA(cmd) { shWith(cmd, false, "Blad", "Ostrzezenie", "polecenie nie powiodlo sie", "kontynuuje") }
  static shA(cmd, allowFail) { shWith(cmd, allowFail, "Blad", "Ostrzezenie", "polecenie nie powiodlo sie", "kontynuuje") }

  static shWith(cmd, allowFail, error, warning, what, cont) {
    System.write("+ " + cmd + "\n")
    if (run(cmd)) return true
    if (allowFail) {
      err("%(warning): %(what) (%(cont)): %(cmd)\n")
      return false
    }
    die("%(error): %(what): %(cmd)\n")
  }

  static exists(path) { run("test -e " + quote(path)) }
  static isdir(path) { run("test -d " + quote(path)) }

  // odczyt całego pliku; null gdy nie można
  static read(path) {
    var fiber = Fiber.new { File.read(path) }
    var content = fiber.try()
    return fiber.error == null ? content : null
  }

  // zapis; false gdy nie można
  static write(path, content) {
    if (!File.exists(path)) system(": > " + quote(path))
    var fiber = Fiber.new {
      File.create(path) {|f| f.writeBytes(content) }
    }
    fiber.try()
    return fiber.error == null
  }

  // ── cytowanie ──

  // cytowanie dla /bin/sh: 'tekst' z ' -> '\''
  static quote(s) { "'" + s.toString.replace("'", "'\\''") + "'" }

  // odpowiednik string.format("%q", s) z Lua
  static q(s) {
    var out = ["\""]
    var bytes = s.bytes.toList
    var i = 0
    var start = 0
    while (i < bytes.count) {
      var b = bytes[i]
      var rep = null
      if (b == 34 || b == 92 || b == 10) {
        rep = "\\" + String.fromByte(b)
      } else if (b < 32 || b == 127) {
        var digit = i + 1 < bytes.count && bytes[i + 1] >= 48 && bytes[i + 1] <= 57
        var num = b.toString
        if (digit) {
          while (num.count < 3) num = "0" + num
        }
        rep = "\\" + num
      }
      if (rep != null) {
        out.add(slice(s, start, i))
        out.add(rep)
        start = i + 1
      }
      i = i + 1
    }
    out.add(slice(s, start, bytes.count))
    out.add("\"")
    return out.join("")
  }

  // ── tekst po bajtach ──

  // wycinek po BAJTACH [from, to)
  static slice(s, from, to) {
    var out = []
    for (i in from...to) out.add(String.fromByte(s.bytes[i]))
    return out.join("")
  }

  static isSpace(b) { b == 32 || (b >= 9 && b <= 13) }

  static rtrim(s) {
    var n = s.bytes.count
    while (n > 0 && isSpace(s.bytes[n - 1])) n = n - 1
    return n == s.bytes.count ? s : slice(s, 0, n)
  }

  static trim(s) { s.trim(" \t\n\r\x0b\x0c") }

  static lower(s) {
    var out = []
    for (b in s.bytes) out.add(String.fromByte(b >= 65 && b <= 90 ? b + 32 : b))
    return out.join("")
  }

  // odpowiednik file:lines() / gmatch linii
  static lines(s) {
    var l = s.split("\n")
    if (l.count > 0 && l[-1] == "") l.removeAt(-1)
    return l
  }

  static basename(path) { path.split("/")[-1] }
}
