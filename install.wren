import "io" for File, Directory
import "os" for Process

class Installer {
  static marker { ".std-install" }
  static extras { ["std.wren", "LICENSE"] }   // kopiowane dodatkowo w trybie --target

  // ── ścieżki (czysty tekst) ──────────────────────────────────────────────
  static isAbs(p) { p.startsWith("/") }

  static normalize(p) {
    var out = []
    for (seg in p.split("/")) {
      if (seg == "" || seg == ".") continue
      if (seg == "..") {
        if (out.count > 0) out.removeAt(-1)
        continue
      }
      out.add(seg)
    }
    return "/" + out.join("/")
  }

  static abs(p) { normalize(isAbs(p) ? p : Process.cwd + "/" + p) }

  static dirname(p) {
    var i = lastSlash(p)
    return i <= 0 ? "/" : p[0...i]
  }

  static basename(p) {
    var i = lastSlash(p)
    return i < 0 ? p : p[(i + 1)..-1]
  }

  static lastSlash(s) {
    var last = -1
    var i = 0
    for (b in s.bytes) {
      if (b == 47) last = i
      i = i + 1
    }
    return last
  }

  // ── pliki ────────────────────────────────────────────────────────────────
  static mkdirp(path) {
    if (Directory.exists(path)) return
    if (path != "/") mkdirp(dirname(path))
    Directory.create(path)
  }

  static readOrNull(path) {
    var f = Fiber.new { File.read(path) }
    var text = f.try()
    return f.error == null ? text : null
  }

  // true, gdy zapisano (nowy lub zmieniony plik); false, gdy był identyczny
  static writeIfChanged(path, content) {
    var old = File.exists(path) ? readOrNull(path) : null
    if (old == content) return false
    File.create(path) {|f| f.writeBytes(content) }
    return true
  }

  static lessThan(a, b) {
    var x = a.bytes
    var y = b.bytes
    var n = x.count < y.count ? x.count : y.count
    for (i in 0...n) if (x[i] != y[i]) return x[i] < y[i]
    return x.count < y.count
  }

  // nazwy modułów z src/ (bez ".wren"), posortowane
  static modules(srcDir) {
    var names = []
    for (entry in Directory.list(srcDir)) {
      if (entry.endsWith(".wren") && entry.count > 5) names.add(entry[0...(entry.count - 5)])
    }
    names.sort {|a, b| lessThan(a, b) }
    return names
  }

  static readMarker(dir) {
    var text = readOrNull(dir + "/" + marker)
    if (text == null) return []
    return text.split("\n").where {|l| l.trim() != "" }.toList
  }

  // ── interpreter i weryfikacja ───────────────────────────────────────────
  static interpreter { Process.allArguments[0] }

  // Próbny import wszystkich modułów z katalogu [dir] (względnie, tak jak robi to std).
  // Zwraca null przy sukcesie albo opis błędu.
  static verify(dir, names) {
    var lines = []
    for (n in names) lines.add("import \"./%(n)\"")
    var probe = dir + "/.std-install-check.wren"
    File.create(probe) {|f| f.writeBytes(lines.join("\n") + "\n") }
    var code = Process.exec(interpreter, [probe])
    File.delete(probe)
    return code == 0 ? null : "próbny import modułów w %(dir) zakończył się kodem %(code)"
  }

  // ── główna logika ───────────────────────────────────────────────────────
  static fail(message) {
    System.write("install.wren: BŁĄD: %(message)\n")
    Process.exit(1)
  }

  static usage {
    return "Użycie: wren install.wren [--here | --target DIR | --check | --clean] [-q]\n" +
           "  (bez opcji działa tylko wewnątrz wren_modules/<pakiet>/; w klonie repo użyj --here)\n" +
           "  Szczegóły: komentarz na początku pliku install.wren."
  }

  static main(args) {
    var scriptPath = abs(Process.allArguments[1])
    var here = dirname(scriptPath)
    var src = here + "/src"

    var mode = "auto"
    var target = null
    var quiet = false
    var i = 0
    while (i < args.count) {
      var a = args[i]
      if (a == "--help" || a == "-h") {
        System.print(usage)
        return 0
      } else if (a == "-q" || a == "--quiet") {
        quiet = true
      } else if (a == "--here" || a == "--check" || a == "--clean") {
        mode = a[2..-1]
      } else if (a == "--target") {
        i = i + 1
        if (i >= args.count) {
          System.write("install.wren: --target wymaga katalogu\n%(usage)\n")
          return 2
        }
        mode = "target"
        target = abs(args[i])
      } else {
        System.write("install.wren: nieznana opcja '%(a)'\n%(usage)\n")
        return 2
      }
      i = i + 1
    }

    if (!Directory.exists(src)) fail("brak katalogu src/ obok install.wren (%(src))")
    var names = modules(src)
    if (names.isEmpty) fail("src/ nie zawiera żadnych modułów .wren")

    var insideModules = basename(dirname(here)) == "wren_modules"
    if (mode == "auto") {
      if (!insideModules) {
        System.print("install.wren: ten plik nie leży w wren_modules/<pakiet>/ - nic nie robię.\n%(usage)")
        return 2
      }
      mode = "here"
    }

    var dest = mode == "target" ? target : here
    if (mode == "target" && (dest == src || dest.startsWith(src + "/"))) fail("--target nie może wskazywać wnętrza src/")
    if (dest == here) mode = mode == "check" ? "check" : (mode == "clean" ? "clean" : "here")

    if (mode == "clean") return clean(src, dest, names, quiet)
    if (mode == "check") return check(dest, names, quiet)
    return install(src, here, dest, names, quiet)
  }

  static install(src, here, dest, names, quiet) {
    mkdirp(dest)
    var changed = 0
    var same = 0
    for (n in names) {
      var content = File.read("%(src)/%(n).wren")
      if (writeIfChanged("%(dest)/%(n).wren", content)) changed = changed + 1 else same = same + 1
    }
    if (dest != here) {
      for (e in extras) {
        if (File.exists("%(here)/%(e)")) writeIfChanged("%(dest)/%(e)", File.read("%(here)/%(e)"))
      }
    }
    // moduły usunięte ze src/ od poprzedniej instalacji
    var removed = 0
    for (old in readMarker(dest)) {
      if (!names.contains(old) && File.exists("%(dest)/%(old).wren")) {
        File.delete("%(dest)/%(old).wren")
        removed = removed + 1
      }
    }
    writeIfChanged(dest + "/" + marker, names.join("\n") + "\n")

    var problem = verify(dest, names)
    if (problem != null) fail(problem)
    if (!quiet) {
      System.print("std: %(names.count) modułów w %(dest) (zmienione: %(changed), bez zmian: %(same)" +
                   (removed > 0 ? ", usunięte nieaktualne: %(removed)" : "") + ") - importy działają")
    }
    return 0
  }

  static check(dest, names, quiet) {
    var missing = names.where {|n| !File.exists("%(dest)/%(n).wren") }.toList
    if (!missing.isEmpty) {
      System.write("install.wren: brakuje w %(dest): %(missing.join(", ")) (uruchom install.wren)\n")
      return 1
    }
    var problem = verify(dest, names)
    if (problem != null) {
      System.write("install.wren: %(problem)\n")
      return 1
    }
    if (!quiet) System.print("std: układ w %(dest) jest kompletny (%(names.count) modułów), importy działają")
    return 0
  }

  static clean(src, dest, names, quiet) {
    var removed = 0
    var candidates = readMarker(dest)
    for (n in names) if (!candidates.contains(n)) candidates.add(n)
    for (n in candidates) {
      var path = "%(dest)/%(n).wren"
      if (!File.exists(path)) continue
      // plik spoza listy instalatora kasujemy tylko, gdy jest kopią modułu z src/
      var generated = readMarker(dest).contains(n) || readOrNull(path) == readOrNull("%(src)/%(n).wren")
      if (generated) {
        File.delete(path)
        removed = removed + 1
      }
    }
    if (File.exists(dest + "/" + marker)) File.delete(dest + "/" + marker)
    if (!quiet) System.print("std: usunięto %(removed) wygenerowanych plików z %(dest)")
    return 0
  }
}

Process.exit(Installer.main(Process.arguments))
