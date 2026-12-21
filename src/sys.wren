import "os" for Process
import "io" for File, Directory, Stdout, Stderr
import "essentials" for Time

class Sys {
  // ── środowisko ────────────────────────────────────────────────────────

  // Odpowiednik os.getenv: String albo null. Wartości nadpisane przez
  // `setenv`/`unsetenv` mają pierwszeństwo; reszta jest czytana raz z
  // prawdziwego środowiska i buforowana.
  static getenv(name) {
    checkName_(name)
    if (__unset != null && __unset.containsKey(name)) return null
    if (__set != null && __set.containsKey(name)) return __set[name]
    if (__cache == null) __cache = {}
    if (__cache.containsKey(name)) return __cache[name]
    var out = capture_(["sh", "-c", "if [ \"${%(name)+x}\" ]; then printf 'x\%s' \"$%(name)\"; fi"])
    var value = out == "" ? null : out[1..-1]
    __cache[name] = value
    return value
  }

  static getenv(name, fallback) {
    var v = getenv(name)
    return (v == null || v == "") ? fallback : v
  }

  // Ustawia zmienną dla WSZYSTKICH późniejszych procesów potomnych
  // (run/spawn/exec) - tak jak setenv(3) w procesie.
  static setenv(name, value) {
    checkName_(name)
    if (__set == null) __set = {}
    __set[name] = value.toString
    if (__unset != null) __unset.remove(name)
  }

  static unsetenv(name) {
    checkName_(name)
    if (__unset == null) __unset = {}
    __unset[name] = true
    if (__set != null) __set.remove(name)
  }

  static checkName_(name) {
    if (!(name is String) || name == "") Fiber.abort("Sys: nazwa zmiennej musi być niepustym tekstem")
    var first = true
    for (b in name.bytes) {
      var alpha = (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 95
      var digit = b >= 48 && b <= 57
      if (!(alpha || (digit && !first))) Fiber.abort("Sys: niepoprawna nazwa zmiennej środowiskowej: %(name)")
      first = false
    }
  }

  static withEnv_(argv) {
    var hasSet = __set != null && !__set.isEmpty
    var hasUnset = __unset != null && !__unset.isEmpty
    if (!hasSet && !hasUnset) return argv
    var p = ["env"]
    if (hasUnset) for (n in __unset.keys) {
      p.add("-u")
      p.add(n)
    }
    if (hasSet) for (e in __set) p.add("%(e.key)=%(e.value)")
    return p + argv
  }

  // ── uruchamianie procesów ─────────────────────────────────────────────

  // Skrypt-opakowanie: (1) oddaje dziecku stdin runnera (Process.exec zamyka
  // go), (2) zamienia śmierć od sygnału na 128+n zamiast 0.
  static prelude_ {
    return "if (: </proc/%(Process.pid)/fd/0) 2>/dev/null; then exec </proc/%(Process.pid)/fd/0; fi\n"
  }

  static wrapper_ { prelude_ + "\"$@\"\nexit $?" }

  // Uruchamia argv (lista, bez powłoki) z odziedziczonym stdout/stderr.
  // Zwraca kod wyjścia (128+n po sygnale, 127 gdy brak programu).
  static call(argv) {
    check_(argv)
    Stdout.flush()
    return Process.exec("/bin/sh", ["-c", wrapper_, "sh"] + withEnv_(argv))
  }

  // Jak `call`, ale z powłoką: `sh -c <polecenie>`. Tylko dla gotowych,
  // zaufanych poleceń (potoki, przekierowania) - cytuj przez Shell.quote.
  static shell(command) {
    return call(["/bin/sh", "-c", command])
  }

  // [kodWyjścia, stdout]. `timeout` w sekundach (0 = bez limitu; po
  // przekroczeniu kod to 124, jak w `timeout(1)`), `capture` = zbierz stdout
  // (inaczej stdout idzie na terminal, a drugi element to ""), `quietErr` =
  // stderr do /dev/null.
  static run(argv, timeout, capture, quietErr) {
    check_(argv)
    var cmd = argv
    if (timeout > 0) cmd = ["timeout", "-k", "2", timeout.toString] + cmd
    cmd = withEnv_(cmd)
    var tail = quietErr ? " 2>/dev/null" : ""
    if (!capture) {
      Stdout.flush()
      var code = Process.exec("/bin/sh", ["-c", wrapper_.replace("\"$@\"\n", "\"$@\"%(tail)\n"), "sh"] + cmd)
      return [code, ""]
    }
    var dir = tempDir_()
    var out = dir + "/out"
    var script = prelude_ + "out=$1; shift\n\"$@\" >\"$out\"%(tail)\nexit $?"
    Stdout.flush()
    var code2 = Process.exec("/bin/sh", ["-c", script, "sh", out] + cmd)
    var text = File.exists(out) ? File.read(out) : ""
    removeTree_(dir)
    return [code2, text]
  }

  static run(argv) { run(argv, 0, false, false)[0] }

  // Stdout polecenia (bez zmian) albo null, gdy kod wyjścia != 0.
  static output(argv) {
    var r = run(argv, 0, true, true)
    return r[0] == 0 ? r[1] : null
  }

  // Jak `exec(3)`: kończy runner kodem wyjścia programu. Gdy [logPath] nie
  // jest null, stdout i stderr idą do tego pliku (`> plik 2>&1`).
  // Nie wraca (poza błędem uruchomienia).
  static exec(argv, logPath) {
    check_(argv)
    var cmd = withEnv_(argv)
    Stdout.flush()
    var code
    if (logPath == null) {
      code = Process.exec("/bin/sh", ["-c", wrapper_, "sh"] + cmd)
    } else {
      code = Process.exec("/bin/sh", ["-c", prelude_ + "log=$1; shift\n\"$@\" >\"$log\" 2>&1\nexit $?", "sh", logPath] + cmd)
    }
    exit(code)
  }

  static check_(argv) {
    if (!(argv is List) || argv.count == 0) Fiber.abort("Sys: argv musi być niepustą listą")
    for (a in argv) if (!(a is String)) Fiber.abort("Sys: każdy element argv musi być tekstem")
  }

  // stdout polecenia (bez powłoki) - "" przy błędzie; wewnętrzny skrót.
  static capture_(argv) {
    var dir = tempDir_()
    var out = dir + "/out"
    Stdout.flush()
    Process.exec("/bin/sh", ["-c", "out=$1; shift\n\"$@\" >\"$out\" 2>/dev/null\nexit $?", "sh", out] + argv)
    var text = File.exists(out) ? File.read(out) : ""
    removeTree_(dir)
    return text
  }

  // Prywatny katalog roboczy 0700 (mkdir -m 700 nie podąża za symlinkami).
  static tempDir_() {
    if (__seq == null) __seq = 0
    __seq = __seq + 1
    var dir = "/tmp/.wrenstd-%(Process.pid)-%(__seq)"
    var rc = Process.exec("mkdir", ["-m", "700", dir])
    if (rc != 0) Fiber.abort("Sys: nie można utworzyć katalogu tymczasowego " + dir)
    return dir
  }

  static removeTree_(dir) {
    if (dir.startsWith("/tmp/.wrenstd-")) Process.exec("rm", ["-rf", dir])
  }

  // ── procesy w tle ─────────────────────────────────────────────────────

  // Uruchamia argv w tle (jak `cmd > plik 2>&1 &`), zwraca pid. Kod wyjścia
  // zbiera `poll`/`wait`.
  static spawn(argv, logPath) {
    check_(argv)
    var dir = tempDir_()
    var script = "d=$1; log=$2; shift 2\n" +
                 "( \"$@\" >\"$log\" 2>&1 </dev/null & echo $! >\"$d/pid\"; wait $!; echo $? >\"$d/status\" ) >/dev/null 2>&1 &\n" +
                 "while [ ! -s \"$d/pid\" ]; do :; done"
    var rc = Process.exec("/bin/sh", ["-c", script, "sh", dir, logPath == null ? "/dev/null" : logPath] + withEnv_(argv))
    if (rc != 0 || !File.exists(dir + "/pid")) {
      removeTree_(dir)
      Fiber.abort("Sys.spawn: nie udało się uruchomić " + argv[0])
    }
    var pid = Num.fromString(File.read(dir + "/pid").trim())
    if (__jobs == null) __jobs = {}
    __jobs[pid] = dir
    return pid
  }

  // -1 = nadal działa; inaczej kod wyjścia (wynik jest zapamiętany).
  static poll(pid) {
    if (__jobs == null || !__jobs.containsKey(pid)) Fiber.abort("Sys.poll: nieznany pid %(pid) (nie z Sys.spawn)")
    var dir = __jobs[pid]
    if (dir is Num) return dir
    var status = dir + "/status"
    if (!File.exists(status)) return -1
    var text = File.read(status).trim()
    if (text == "") return -1
    var code = Num.fromString(text)
    removeTree_(dir)
    __jobs[pid] = code
    return code
  }

  static wait(pid) {
    while (true) {
      var code = poll(pid)
      if (code >= 0) return code
      sleep(0.05)
    }
  }

  static kill(pid, signal) {
    if (!(pid is Num) || pid < 1) Fiber.abort("Sys.kill: niepoprawny pid")
    return Process.exec("/bin/sh", ["-c", "kill -s \"$1\" \"$2\" 2>/dev/null", "sh", signal.toString, pid.toString]) == 0
  }

  // Po `watch(pid)` ten proces jest zabijany (SIGTERM) przy `Sys.exit`
  // (odpowiednik `trap 'kill $pid' EXIT`).
  static watch(pid) { __watched = pid }
  static unwatch() { __watched = null }

  static sleep(seconds) {
    Stdout.flush()
    Process.exec("sleep", [seconds.toString])
  }

  // ── czas i wyjście ────────────────────────────────────────────────────

  static time() { (Time.now() / 1000).floor }

  static out(text) {
    System.write(text.toString)
    Stdout.flush()
  }

  static err(text) {
    Stdout.flush()
    Stderr.write(text.toString)
  }

  static exit(code) {
    if (__watched != null) {
      kill(__watched, 15)
      __watched = null
    }
    Stdout.flush()
    Process.exit(code)
  }

  // ── pliki i uprawnienia ───────────────────────────────────────────────

  static mkdtemp(template) {
    var r = run(["mktemp", "-d", template], 0, true, true)
    if (r[0] != 0) Fiber.abort("Sys.mkdtemp nie powiodło się: " + template)
    return r[1].trimEnd("\n")
  }

  // [mode] to liczba, np. 0o700 podane jako 448.
  static chmod(path, mode) {
    if (!(mode is Num) || mode < 0 || mode != mode.floor) Fiber.abort("Sys.chmod: tryb musi być liczbą naturalną")
    if (Process.exec("chmod", [octal_(mode), path]) != 0) Fiber.abort("Sys.chmod nie powiodło się: " + path)
  }

  // Uprawnienia (st_mode & 07777) albo -1.
  static fileMode(path) {
    var r = run(["stat", "-c", "\%a", path], 0, true, true)
    if (r[0] != 0) return -1
    var n = 0
    for (b in r[1].trim().bytes) n = n * 8 + (b - 48)
    return n
  }

  static isExecutable(path) { Process.exec("/bin/sh", ["-c", "[ -x \"$1\" ] && [ ! -d \"$1\" ]", "sh", path]) == 0 }
  static isSocket(path) { Process.exec("test", ["-S", path]) == 0 }
  static uid() { Num.fromString(run(["id", "-u"], 0, true, true)[1].trim()) }

  // Ścieżka do działającego runnera (jak /proc/self/exe).
  static selfExe() {
    var r = run(["readlink", "-f", "/proc/%(Process.pid)/exe"], 0, true, true)
    return r[0] == 0 ? r[1].trimEnd("\n") : which(Process.allArguments[0])
  }

  // Szuka programu w PATH (jak `command -v`).
  static which(name) {
    if (name.contains("/")) return isExecutable(name) ? name : null
    var path = getenv("PATH")
    if (path == null) return null
    for (dir in path.split(":")) {
      if (dir == "") continue
      var candidate = dir + "/" + name
      if (isExecutable(candidate)) return candidate
    }
    return null
  }

  static octal_(n) {
    if (n == 0) return "0"
    var digits = []
    while (n > 0) {
      digits.add((n % 8).toString)
      n = (n / 8).floor
    }
    return digits[-1..0].join("")
  }
}
