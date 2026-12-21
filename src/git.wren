import "./sys" for Sys
import "./fs" for Fs

class Git {
  // `env GIT_TERMINAL_PROMPT=0 git ...` - brak interaktywnych pytań o login.
  static cmd_(args) { ["env", "GIT_TERMINAL_PROMPT=0", "git", "-c", "advice.detachedHead=false"] + args }

  static call_(args) { Sys.call(cmd_(args)) == 0 }

  static out_(args) {
    var r = Sys.run(cmd_(args), 0, true, true)
    return r[0] == 0 ? r[1].trimEnd("\n") : null
  }

  static available { Sys.which("git") != null }
  static version { out_(["--version"]) }

  static clone(url, dest) { clone(url, dest, {}) }
  // opts: {"depth": 1, "branch": "main"}  (branch może być tagiem)
  static clone(url, dest, opts) {
    var args = ["clone", "-q"]
    // --depth jest ignorowane (i głośne) przy klonowaniu ze ścieżki lokalnej
    if (opts.containsKey("depth") && !isLocal_(url)) args = args + ["--depth", opts["depth"].toString]
    if (opts.containsKey("branch")) args = args + ["--branch", opts["branch"]]
    return call_(args + ["--", url, dest])
  }

  static isLocal_(url) { !url.contains("://") && !url.startsWith("git@") && !url.contains("@") }

  static fetch(dir) { call_(["-C", dir, "fetch", "-q", "--tags", "--force", "origin"]) }

  // Odłączony HEAD na [ref] (tag, gałąź lub sha).
  static checkout(dir, ref) { call_(["-C", dir, "checkout", "-q", "--detach", ref]) }

  // sha, na które wskazuje [ref] w [dir] (albo null)
  static resolve(dir, ref) { out_(["-C", dir, "rev-parse", "--verify", "-q", ref + "^{commit}"]) }
  static head(dir) { out_(["-C", dir, "rev-parse", "HEAD"]) }

  static isRepo(dir) { Fs.isDir(dir) && out_(["-C", dir, "rev-parse", "--git-dir"]) != null }
  static isClean(dir) { out_(["-C", dir, "status", "--porcelain"]) == "" }

  // Mapa "refs/heads/main" -> sha dla zdalnego repo (albo null przy błędzie).
  static lsRemote(url) {
    var text = out_(["ls-remote", "--", url])
    if (text == null) return null
    var refs = {}
    for (line in text.split("\n")) {
      var tab = line.indexOf("\t")
      if (tab < 0) continue
      refs[line[(tab + 1)..-1]] = line[0...tab]
    }
    return refs
  }

  // Nazwy tagów zdalnego repo (bez "^{}"), albo null przy błędzie.
  static tags(url) {
    var refs = lsRemote(url)
    if (refs == null) return null
    var names = []
    for (ref in refs.keys) {
      if (ref.startsWith("refs/tags/") && !ref.endsWith("^{}")) names.add(ref["refs/tags/".count..-1])
    }
    return names
  }

  // sha dla [ref] (tag/gałąź/"HEAD") w zdalnym repo bez klonowania; null gdy brak.
  static remoteSha(url, ref) {
    var refs = lsRemote(url)
    if (refs == null) return null
    for (candidate in ["refs/tags/%(ref)^{}", "refs/tags/%(ref)", "refs/heads/%(ref)", ref]) {
      if (refs.containsKey(candidate)) return refs[candidate]
    }
    return null
  }
}
