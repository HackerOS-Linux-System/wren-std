class Version {
  construct new_(major, minor, patch, pre, build) {
    _major = major
    _minor = minor
    _patch = patch
    _pre = pre
    _build = build
  }
  major { _major }
  minor { _minor }
  patch { _patch }
  pre { _pre }          // lista identyfikatorów (puste = wydanie stabilne)
  build { _build }
  isPrerelease { _pre.count > 0 }
  toString {
    var s = "%(_major).%(_minor).%(_patch)"
    if (_pre.count > 0) s = s + "-" + _pre.join(".")
    if (_build != "") s = s + "+" + _build
    return s
  }
}

class Semver {
  // Zwraca Version albo null, gdy tekst nie jest wersją.
  static parse(text) {
    if (!(text is String)) return null
    var s = text.trim()
    if (s.startsWith("v") || s.startsWith("V") || s.startsWith("=")) s = s[1..-1]
    var build = ""
    var plus = s.indexOf("+")
    if (plus >= 0) {
      build = s[(plus + 1)..-1]
      s = s[0...plus]
    }
    var pre = []
    var dash = s.indexOf("-")
    if (dash >= 0) {
      var p = s[(dash + 1)..-1]
      if (p == "") return null
      pre = p.split(".")
      s = s[0...dash]
    }
    var nums = s.split(".")
    if (nums.count < 1 || nums.count > 3) return null
    var out = []
    for (n in nums) {
      if (n == "" || !isDigits_(n)) return null
      out.add(Num.fromString(n))
    }
    while (out.count < 3) out.add(0)
    for (id in pre) {
      if (id == "") return null
    }
    return Version.new_(out[0], out[1], out[2], pre, build)
  }

  static valid(text) { parse(text) != null }

  static isDigits_(s) {
    for (b in s.bytes) if (b < 48 || b > 57) return false
    return true
  }

  static v_(x) {
    var v = x is Version ? x : parse(x)
    if (v == null) Fiber.abort("Semver: niepoprawna wersja '%(x)'")
    return v
  }

  // -1, 0 albo 1 (build jest ignorowany, zgodnie ze specyfikacją).
  static compare(a, b) {
    var x = v_(a)
    var y = v_(b)
    if (x.major != y.major) return x.major < y.major ? -1 : 1
    if (x.minor != y.minor) return x.minor < y.minor ? -1 : 1
    if (x.patch != y.patch) return x.patch < y.patch ? -1 : 1
    var xp = x.pre
    var yp = y.pre
    if (xp.isEmpty && yp.isEmpty) return 0
    if (xp.isEmpty) return 1
    if (yp.isEmpty) return -1
    var n = xp.count < yp.count ? xp.count : yp.count
    for (i in 0...n) {
      var c = compareId_(xp[i], yp[i])
      if (c != 0) return c
    }
    if (xp.count == yp.count) return 0
    return xp.count < yp.count ? -1 : 1
  }

  static compareId_(a, b) {
    var an = isDigits_(a)
    var bn = isDigits_(b)
    if (an && bn) {
      var x = Num.fromString(a)
      var y = Num.fromString(b)
      return x == y ? 0 : (x < y ? -1 : 1)
    }
    if (an) return -1
    if (bn) return 1
    if (a == b) return 0
    var x2 = a.bytes
    var y2 = b.bytes
    var n = x2.count < y2.count ? x2.count : y2.count
    for (i in 0...n) {
      if (x2[i] != y2[i]) return x2[i] < y2[i] ? -1 : 1
    }
    return x2.count == y2.count ? 0 : (x2.count < y2.count ? -1 : 1)
  }

  // Sortuje listę wersji (tekstów) rosnąco; zwraca NOWĄ listę.
  static sort(list) {
    var copy = list.toList
    copy.sort {|a, b| compare(a, b) < 0 }
    return copy
  }

  // Największa wersja z listy (element wejściowy) albo null.
  // Wersje wstępne (-alpha...) są pomijane, chyba że to jedyne.
  static latest(list) { latest(list, false) }
  static latest(list, includePre) {
    var best = null
    for (item in list) {
      var v = parse(item)
      if (v == null) continue
      if (v.isPrerelease && !includePre) continue
      if (best == null || compare(item, best) > 0) best = item
    }
    if (best == null && !includePre) return latest(list, true)
    return best
  }

  // Czy [version] mieści się w [range]?
  static satisfies(version, range) {
    var v = v_(version)
    var text = range.trim()
    if (text == "" || text == "*" || text == "x" || text == "latest") return true
    for (alt in text.split("||")) {
      if (allMatch_(v, alt.trim())) return true
    }
    return false
  }

  static allMatch_(v, clause) {
    if (clause == "" || clause == "*") return true
    var tokens = clause.split(" ").where {|t| t != "" }.toList
    // ">= 1.0" (operator oddzielony spacją) -> skleja z kolejnym tokenem
    var merged = []
    var i = 0
    while (i < tokens.count) {
      var t = tokens[i]
      if (isOp_(t) && i + 1 < tokens.count) {
        merged.add(t + tokens[i + 1])
        i = i + 2
      } else {
        merged.add(t)
        i = i + 1
      }
    }
    for (t in merged) if (!match_(v, t)) return false
    return true
  }

  static isOp_(t) { t == ">" || t == ">=" || t == "<" || t == "<=" || t == "=" || t == "^" || t == "~" }

  static match_(v, token) {
    var op = "="
    var rest = token
    for (candidate in [">=", "<=", ">", "<", "=", "^", "~"]) {
      if (token.startsWith(candidate)) {
        op = candidate
        rest = token[candidate.count..-1]
        break
      }
    }
    var base = parse(rest)
    if (base == null) Fiber.abort("Semver: niepoprawny zakres '%(token)'")
    var c = compare(v, base)
    if (op == "=") return c == 0
    if (op == ">") return c > 0
    if (op == ">=") return c >= 0
    if (op == "<") return c < 0
    if (op == "<=") return c <= 0
    if (op == "^") {
      if (c < 0) return false
      var upper
      if (base.major > 0) {
        upper = "%(base.major + 1).0.0"
      } else if (base.minor > 0) {
        upper = "0.%(base.minor + 1).0"
      } else {
        upper = "0.0.%(base.patch + 1)"
      }
      return compare(v, upper) < 0
    }
    // ~
    if (c < 0) return false
    return compare(v, "%(base.major).%(base.minor + 1).0") < 0
  }
}
