import "os" for Process

class Path {
  static isAbsolute(p) { p.startsWith("/") }

  static join(a, b) {
    if (a == "") return b
    if (b == "" ) return a
    if (isAbsolute(b)) return b
    return a.endsWith("/") ? a + b : a + "/" + b
  }
  static join(a, b, c) { join(join(a, b), c) }
  static join(parts) {
    var out = ""
    for (p in parts) out = join(out, p)
    return out
  }

  // Usuwa "." i puste segmenty, składa "..". Nie podąża za symlinkami.
  static normalize(p) {
    if (p == "") return "."
    var abs = isAbsolute(p)
    var out = []
    for (seg in p.split("/")) {
      if (seg == "" || seg == ".") continue
      if (seg == "..") {
        if (out.count > 0 && out[-1] != "..") {
          out.removeAt(-1)
        } else if (!abs) {
          out.add("..")
        }
        continue
      }
      out.add(seg)
    }
    var joined = out.join("/")
    if (abs) return "/" + joined
    return joined == "" ? "." : joined
  }

  static dirname(p) {
    var trimmed = p.count > 1 ? p.trimEnd("/") : p
    var i = lastSlash_(trimmed)
    if (i < 0) return "."
    if (i == 0) return "/"
    return trimmed[0...i]
  }

  static basename(p) {
    var trimmed = p.count > 1 ? p.trimEnd("/") : p
    if (trimmed == "/") return "/"
    var i = lastSlash_(trimmed)
    return i < 0 ? trimmed : trimmed[(i + 1)..-1]
  }

  static basename(p, suffix) {
    var b = basename(p)
    return (suffix != "" && b != suffix && b.endsWith(suffix)) ? b[0...(b.count - suffix.count)] : b
  }

  // Rozszerzenie z kropką (".wren") albo "".
  static ext(p) {
    var b = basename(p)
    var i = -1
    var n = 0
    for (c in b) {
      if (c == ".") i = n
      n = n + 1
    }
    return i <= 0 ? "" : b[i..-1]
  }

  static stem(p) { basename(p, ext(p)) }

  // Ścieżka bezwzględna i znormalizowana (względem bieżącego katalogu).
  static resolve(p) { normalize(isAbsolute(p) ? p : join(Process.cwd, p)) }

  static lastSlash_(s) {
    var last = -1
    var i = 0
    for (b in s.bytes) {
      if (b == 47) last = i
      i = i + 1
    }
    return last
  }
}
