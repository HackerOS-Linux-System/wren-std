import "io" for Directory
import "json" for JSON
import "./sys" for Sys
import "./fs" for Fs
import "./path" for Path
import "./git" for Git
import "./net" for Net
import "./hk" for Hk, HkError
import "./semver" for Semver

class Hpm {
  // ── konfiguracja ────────────────────────────────────────────────────────
  static bin { Sys.getenv("HPM_BIN", "hpm") }
  static available { Sys.which(bin) != null }

  // "1.0.0" albo null
  static version {
    var text = capture(["--version"])
    if (text == null) return null
    var parts = text.trim().split(" ")
    return parts[-1]
  }

  static userHome_ { Sys.getenv("HOME", "/root") }
  static home { Path.join(userHome_, ".hackeros/hpm") }
  static storeDir { Path.join(home, "store") }
  static cacheDir { Path.join(home, "cache") }
  static binDir { Path.join(userHome_, ".local/bin") }

  static defaultIndexUrl {
    return "https://raw.githubusercontent.com/HackerOS-Linux-System/HackerOS-Package-Manager/main/repo/repo.json"
  }
  static indexUrl { Sys.getenv("HPM_REPO_JSON_URL", defaultIndexUrl) }

  // ── stan lokalny ────────────────────────────────────────────────────────

  // Zainstalowana, aktywna wersja albo null.
  static currentVersion(name) {
    checkName_(name)
    var text = Fs.tryRead(Path.join(storeDir, name, "current.hpm-marker"))
    if (text == null || text.trim() == "") return null
    return text.trim()
  }

  static isInstalled(name) { currentVersion(name) != null }

  // isInstalled z warunkiem na wersję, np. Hpm.satisfies("wren", ">=0.3")
  static satisfies(name, range) {
    var v = currentVersion(name)
    return v != null && Semver.valid(v) && Semver.satisfies(v, range)
  }

  // Wszystkie wersje w store (rosnąco).
  static versions(name) {
    checkName_(name)
    var dir = Path.join(storeDir, name)
    if (!Fs.isDir(dir)) return []
    var found = Directory.list(dir).where {|v|
      return v != "current" && !v.startsWith(".") && Fs.isDir(Path.join(dir, v))
    }.toList
    if (found.all {|v| Semver.valid(v) }) return Semver.sort(found)
    found.sort {|a, b| Fs.lessThan_(a, b) }
    return found
  }

  // Mapa: nazwa -> aktywna wersja.
  static installed {
    var out = {}
    if (!Fs.isDir(storeDir)) return out
    for (name in Directory.list(storeDir)) {
      if (!validName(name)) continue
      var v = currentVersion(name)
      if (v != null) out[name] = v
    }
    return out
  }

  // Katalog aktywnej wersji albo null.
  static installPath(name) {
    var v = currentVersion(name)
    return v == null ? null : Path.join(storeDir, name, v)
  }

  // ── uruchamianie hpm ────────────────────────────────────────────────────

  // Dowolne polecenie z odziedziczonym terminalem; zwraca kod wyjścia.
  static run(args) { Sys.call([bin] + args) }

  // stdout polecenia bez kolorów ANSI, albo null przy błędzie.
  static capture(args) {
    var r = Sys.run([bin] + args, 0, true, false)
    return r[0] == 0 ? stripAnsi(r[1]) : null
  }

  static ok_(args) { run(args) == 0 }

  // spec: "pkg", "pkg@wersja", "@tag" albo lista takich napisów.
  static install(spec) { install(spec, {}) }
  // opts: {"release": true, "requireSigned": true, "verbose": true}
  static install(spec, opts) {
    var specs = spec is List ? spec : [spec]
    if (specs.isEmpty) return true
    for (s in specs) checkSpec_(s)
    var args = ["install"] + specs
    if (opts["release"] == true) args.add("--release")
    if (opts["requireSigned"] == true) {
      if (opts["release"] != true) Fiber.abort("Hpm.install: requireSigned wymaga release")
      args.add("--require-signed")
    }
    if (opts["verbose"] == true) args.add("--verbose")
    return ok_(args)
  }

  // Instaluje tylko brakujące pakiety (i te w innej wersji niż "pkg@wersja").
  static ensure(spec) {
    var specs = spec is List ? spec : [spec]
    var missing = []
    for (s in specs) {
      checkSpec_(s)
      if (s.startsWith("@")) {
        missing.add(s)
        continue
      }
      var parts = s.split("@")
      var have = currentVersion(parts[0])
      if (have == null || (parts.count > 1 && have != parts[1])) missing.add(s)
    }
    return install(missing)
  }

  static remove(spec) {
    checkSpec_(spec)
    return ok_(["remove", spec])
  }
  static autoremove() { ok_(["autoremove"]) }
  static update() { ok_(["update"]) }
  static upgrade() { ok_(["upgrade"]) }
  static refresh() { ok_(["refresh"]) }

  static switchVersion(name, version) {
    checkName_(name)
    checkSpec_(version)
    return ok_(["switch", name, version])
  }
  static pin(name, version) {
    checkName_(name)
    checkSpec_(version)
    return ok_(["pin", name, version])
  }
  static unpin(name) {
    checkName_(name)
    return ok_(["unpin", name])
  }
  static rollback() { ok_(["rollback"]) }
  static rollback(name) {
    checkName_(name)
    return ok_(["rollback", name])
  }

  // Uruchamia binarkę pakietu w piaskownicy hpm; zwraca kod wyjścia.
  static runBin(name, binName) { runBin(name, binName, []) }
  static runBin(name, binName, args) {
    checkName_(name)
    checkSpec_(binName)
    return run(["run", name, binName] + args)
  }

  // ── zapytania (tekst jak w terminalu, bez kolorów; null przy błędzie) ───
  static search(query) {
    checkSpec_(query)
    return capture(["search", query])
  }
  static info(name) {
    checkName_(name)
    return capture(["info", name])
  }
  static list() { capture(["list"]) }
  static outdated() { capture(["outdated"]) }
  static tags() { capture(["tags"]) }
  static deps(spec) {
    checkSpec_(spec)
    return capture(["deps", spec])
  }
  static diff(name, v1) { diff_([name, v1]) }
  static diff(name, v1, v2) { diff_([name, v1, v2]) }
  static diff_(parts) {
    for (p in parts) checkSpec_(p)
    return capture(["diff"] + parts)
  }

  // ── utrzymanie i tworzenie pakietów ─────────────────────────────────────
  static doctor() { ok_(["doctor"]) }
  static repair() { ok_(["repair"]) }
  static clean() { ok_(["clean"]) }
  static clean(all) { ok_(all ? ["clean", "--all"] : ["clean"]) }
  static verify(name) {
    checkName_(name)
    return ok_(["verify", name])
  }
  // sub: "generate" | "check" | "status" | "diff"
  static lock(sub) { ok_(["lock", sub]) }
  static lock(sub, projectDir) { ok_(["lock", sub, projectDir]) }

  static build() { build({}) }
  // opts: {"name": "...", "output": "plik.hpm", "sign": "KEYID"} - w bieżącym katalogu
  static build(opts) {
    var args = ["build"]
    if (opts["name"] != null) args.add(opts["name"])
    if (opts["output"] != null) args = args + ["--output", opts["output"]]
    if (opts["sign"] != null) args = args + ["--sign", opts["sign"]]
    return ok_(args)
  }
  // Testuje lokalny katalog pakietu (hpm dev).
  static dev(dir) { ok_(["dev", dir]) }

  // ── indeks pakietów ─────────────────────────────────────────────────────

  // Mapa nazwa -> adres, albo null gdy indeksu nie da się pobrać/odczytać.
  static index { index(indexUrl) }
  static index(url) {
    var text = url.startsWith("file://") ? Fs.tryRead(url[7..-1]) : Net.get(url)
    if (text == null) return null
    var f = Fiber.new { JSON.decode(text) }
    var data = f.try()
    if (f.error != null || !(data is Map) || !(data["packages"] is Map)) return null
    return data["packages"]
  }

  // Posortowane nazwy pakietów z indeksu (albo null).
  static packages {
    var idx = index
    if (idx == null) return null
    var names = idx.keys.toList
    names.sort {|a, b| Fs.lessThan_(a, b) }
    return names
  }

  // Rozkłada adres z indeksu na {"repo", "branch", "path"}. Obsługuje całe
  // repo oraz katalog w repo (.../tree/<gałąź>/<katalog>, GitLab /-/tree/,
  // Gitea /src/branch/). "" = domyślna gałąź / katalog główny.
  // Te same reguły co `parse_source` w hpm.
  static parseSource(url) {
    var text = url.trim()
    var whole = {"repo": text, "branch": "", "path": ""}
    if (!text.startsWith("https://") && !text.startsWith("http://")) return whole
    var clean = text.split("#")[0].split("?")[0].trimEnd("/")
    for (marker in ["/-/tree/", "/src/branch/", "/tree/"]) {
      var at = clean.indexOf(marker)
      if (at < 0) continue
      var head = clean[0...at]
      // przed markerem: co najmniej host/właściciel/repo
      if (head.split("://")[1].split("/").count < 3) continue
      var rest = clean[(at + marker.bytes.count)..-1]
      var slash = rest.indexOf("/")
      if (slash < 0) return {"repo": head, "branch": rest, "path": ""}
      return {"repo": head, "branch": rest[0...slash], "path": rest[(slash + 1)..-1].trimEnd("/")}
    }
    return whole
  }

  // parseSource dla pakietu z indeksu (albo null).
  static source(name) {
    var idx = index
    if (idx == null || !idx.containsKey(name)) return null
    return parseSource(idx[name])
  }

  // Treść pliku pakietu (np. "info.hk", "build.toml") z jego repo/katalogu.
  static fetch(name, file) {
    var src = source(name)
    return src == null ? null : fetchFrom(src, file)
  }

  static fetchFrom(src, file) {
    checkRelative_(file)
    var inRepo = src["path"] == "" ? file : src["path"] + "/" + file
    checkRelative_(inRepo)
    var repo = src["repo"].trimEnd("/")
    if (repo.endsWith(".git")) repo = repo[0...-4]

    if (repo.startsWith("https://github.com/")) {
      var base = "https://raw.githubusercontent.com/" + repo["https://github.com/".count..-1]
      var branch = src["branch"] == "" ? "HEAD" : src["branch"]
      return Net.get("%(base)/%(branch)/%(inRepo)")
    }

    // inne serwery: płytki klon do katalogu tymczasowego
    var dir = Fs.tempDir()
    var opts = {"depth": 1}
    if (src["branch"] != "") opts["branch"] = src["branch"]
    var text = null
    if (Git.clone(src["repo"], dir + "/repo", opts)) text = Fs.tryRead(dir + "/repo/" + inRepo)
    Fs.removeAll(dir)
    return text
  }

  // info.hk pakietu z indeksu jako HkConfig (albo null).
  static manifest(name) {
    var text = fetch(name, "info.hk")
    if (text == null) return null
    var cfg = Hk.tryParse(text)
    return cfg is HkError ? null : cfg
  }

  // Wersja z info.hk na czubku gałęzi (albo null).
  static latestVersion(name) {
    var cfg = manifest(name)
    return cfg == null ? null : cfg.getString("metadata.version")
  }

  // ── pomocnicze ──────────────────────────────────────────────────────────

  static validName(name) {
    if (!(name is String) || name == "" || name.startsWith("-") || name.startsWith(".")) return false
    for (b in name.bytes) {
      var alnum = (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57)
      if (!(alnum || b == 45 || b == 46 || b == 95 || b == 43)) return false  // - . _ +
    }
    return true
  }

  static checkName_(name) {
    if (!validName(name)) Fiber.abort("Hpm: niepoprawna nazwa pakietu: '%(name)'")
  }

  // Argument pozycyjny nie może udawać opcji hpm.
  static checkSpec_(s) {
    if (!(s is String) || s == "" || s.startsWith("-")) Fiber.abort("Hpm: niepoprawny argument: '%(s)'")
  }

  static checkRelative_(p) {
    if (p == "" || p.startsWith("/") || p.split("/").any {|seg| seg == ".." }) {
      Fiber.abort("Hpm: niepoprawna ścieżka: '%(p)'")
    }
  }

  // Usuwa sekwencje ANSI "ESC [ ... litera".
  static stripAnsi(text) {
    var parts = text.split("\x1b")
    var out = [parts[0]]
    for (i in 1...parts.count) {
      var seg = parts[i]
      var n = 0
      var end = null
      for (b in seg.bytes) {
        if (n > 0 && b >= 64 && b <= 126) {
          end = n
          break
        }
        n = n + 1
      }
      if (end != null && end + 1 < seg.bytes.count) out.add(seg[(end + 1)..-1])
    }
    return out.join("")
  }
}
