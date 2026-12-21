class HkError {
  construct new_(variant, kind, display) {
    _variant = variant
    _kind = kind
    _display = display
  }
  static io(message) { HkError.new_("Io", "io", "IO error: " + message).with_("message", message) }
  static parse(line, column, message) {
    return HkError.new_("Parse", "parse", "Parse error at line %(line), column %(column): %(message)")
      .with_("line", line).with_("column", column).with_("message", message)
  }
  static typeMismatch(expected, found) {
    return HkError.new_("TypeMismatch", "type", "Type mismatch: expected %(expected), found %(found)")
      .with_("expected", expected).with_("found", found)
  }
  static missingField(n) { HkError.new_("MissingField", "missing", "Missing field: " + n).with_("name", n) }
  static invalidReference(n) { HkError.new_("InvalidReference", "reference", "Invalid reference: " + n).with_("name", n) }
  static cyclicReference(n) { HkError.new_("CyclicReference", "cycle", "Cyclic reference detected: " + n).with_("name", n) }
  static keyConflict(n) { HkError.new_("KeyConflict", "conflict", "Key conflict: " + n).with_("name", n) }

  with_(k, v) {
    if (_f == null) _f = {}
    _f[k] = v
    return this
  }
  variant { _variant }
  /// "io" | "parse" | "type" | "missing" | "reference" | "cycle" | "conflict"
  kind { _kind }
  /// Rust `Display` text.
  display { _display }
  toString { _display }
  line { _f.containsKey("line") ? _f["line"] : null }
  column { _f.containsKey("column") ? _f["column"] : null }
  /// Parse errors: the message without the "Parse error at ..." prefix.
  message { _f.containsKey("message") ? _f["message"] : null }
  expected { _f.containsKey("expected") ? _f["expected"] : null }
  found { _f.containsKey("found") ? _f["found"] : null }
  name { _f.containsKey("name") ? _f["name"] : null }

  static hint_(m) {
    if (m.contains("Expected key or map header")) return "every non-blank, non-comment line must start with one or more '-' followed by '>', e.g. \"-> key => value\""
    if (m.contains("Expected '>' after dashes")) return "dashes must be immediately followed by '>', e.g. \"-> key\" not \"- key\" or \"->key \""
    if (m.contains("Missing key after '>'") || m.contains("Empty key") || m.contains("Empty map key")) return "write a key name right after '>', e.g. \"-> name => value\""
    if (m.contains("Inconsistent nesting level")) return "nesting must increase by exactly one dash per level: '->', then '-->', then '--->' — don't skip a level"
    if (m.contains("Unclosed array")) return "every '[' that opens an array needs a matching ']' — check for a missing closing bracket"
    if (m.contains("Unclosed section header")) return "section headers need a closing ']', e.g. \"[metadata]\""
    if (m.contains("Empty section name")) return "put a name between the brackets, e.g. \"[metadata]\" not \"[]\""
    if (m.contains("Expected section header")) return "top-level content must start with a \"[section]\" header before any \"-> key => value\" lines"
    if (m.contains("Empty value")) return "there's nothing after '=>' — remove the key or give it a value"
    return null
  }

  /// rustc-style text (plain, no colours): message, `-->` location, boxed snippet, hint.
  render(source) {
    var out = []
    if (_variant == "Parse") {
      out.add("error: %(message)\n")
      out.add("  --> line %(line), column %(column)\n")
      var lines = HkStr.lines(source)
      var ln = line
      if (ln != 0 && ln <= lines.count) {
        var width = ln.toString.count
        var gut = Fn.new {|n, c| out.add("  " + HkStr.padLeft(n.toString, width) + " | " + c + "\n") }
        if (ln > 1) gut.call(ln - 1, lines[ln - 2])
        gut.call(ln, lines[ln - 1])
        var off = column > 0 ? column - 1 : 0
        out.add("  " + HkStr.padLeft("", width) + " | " + (" " * off) + "^\n")
        if (ln < lines.count) gut.call(ln + 1, lines[ln])
      }
      var h = HkError.hint_(message)
      if (h != null) out.add("  hint: " + h + "\n")
    } else if (_variant == "TypeMismatch") {
      out.add("error: type mismatch\n  expected %(expected), found %(found)\n")
    } else if (_variant == "InvalidReference") {
      out.add("error: invalid reference\n  %(name)\n  hint: the referenced key must exist and be reachable from the top of the file\n")
    } else if (_variant == "CyclicReference") {
      out.add("error: cyclic reference\n  %(name)\n  hint: this key (transitively) refers back to itself through `${...}` interpolation\n")
    } else if (_variant == "KeyConflict") {
      out.add("error: key conflict\n  duplicate key '%(name)' in the same map\n")
    } else if (_variant == "MissingField") {
      out.add("error: missing field\n  '%(name)' is required but was not found\n")
    } else {
      out.add("error: I/O error\n  %(message)\n")
    }
    return out.join("")
  }
}

/// Runs `fn`; returns `[true, result]` or `[false, HkError]`. Anything that is
/// not an HkError (a genuine bug / runtime error) is re-raised.
class HkTry {
  static run(fn) {
    var f = Fiber.new(fn)
    var r = f.try()
    if (f.error == null) return [true, r]
    if (f.error is HkError) return [false, f.error]
    Fiber.abort(f.error)
  }
}

/// Insertion-ordered string-keyed map (Rust `IndexMap`).
class HkMap {
  construct new() {
    _keys = []
    _vals = {}
  }
  keys { _keys }
  count { _keys.count }
  has(k) { _vals.containsKey(k) }
  /// value, or null when absent (check `has` for stored `null`-free values; false is a real value)
  get(k) { _vals[k] }
  set(k, v) {
    if (!_vals.containsKey(k)) _keys.add(k)
    _vals[k] = v
  }
  /// shift_remove: later keys move up. Returns [found, value].
  remove(k) {
    if (!_vals.containsKey(k)) return [false, null]
    var v = _vals[k]
    _vals.remove(k)
    _keys.removeAt(_keys.indexOf(k))
    return [true, v]
  }
}

/// Byte-oriented string helpers (Wren strings index by byte offset).
class HkStr {
  /// `indexOf` that accepts start == length (Wren aborts there); returns -1 when not found.
  static indexFrom(s, needle, pos) {
    if (pos >= s.bytes.count) return -1
    return s.indexOf(needle, pos)
  }

  /// Lua-style 1-based inclusive substring.
  static sub(s, i, j) {
    var n = s.bytes.count
    if (j > n) j = n
    if (i < 1) i = 1
    if (i > j) return ""
    return s[(i - 1)..(j - 1)]
  }
  static padLeft(s, w) { s.count >= w ? s : (" " * (w - s.count)) + s }

  // byte length of the Unicode White_Space char starting at 0-based byte i, or 0
  static wsAt_(b, i) {
    var n = b.count
    if (i >= n) return 0
    var c = b[i]
    if (c == 32 || (c >= 9 && c <= 13)) return 1
    if (c == 0xC2) {
      if (i + 1 < n && (b[i + 1] == 0x85 || b[i + 1] == 0xA0)) return 2
    }
    if (c == 0xE1) {
      if (i + 2 < n && b[i + 1] == 0x9A && b[i + 2] == 0x80) return 3
    }
    if (c == 0xE2 && i + 2 < n) {
      var d = b[i + 1]
      var e = b[i + 2]
      if (d == 0x80 && ((e >= 0x80 && e <= 0x8A) || e == 0xA8 || e == 0xA9 || e == 0xAF)) return 3
      if (d == 0x81 && e == 0x9F) return 3
    }
    if (c == 0xE3) {
      if (i + 2 < n && b[i + 1] == 0x80 && b[i + 2] == 0x80) return 3
    }
    return 0
  }
  static wsBefore_(b, j) { // char ending at 0-based byte j
    var c = b[j]
    if (c == 32 || (c >= 9 && c <= 13)) return 1
    if (j >= 1 && HkStr.wsAt_(b, j - 1) == 2) return 2
    if (j >= 2 && HkStr.wsAt_(b, j - 2) == 3) return 3
    return 0
  }
  static trimStart(s) {
    var b = s.bytes
    var i = 0
    while (true) {
      var n = HkStr.wsAt_(b, i)
      if (n == 0) break
      i = i + n
    }
    return i == 0 ? s : HkStr.sub(s, i + 1, b.count)
  }
  static trimEnd(s) {
    var b = s.bytes
    var j = b.count - 1
    while (j >= 0) {
      var n = HkStr.wsBefore_(b, j)
      if (n == 0) break
      j = j - n
    }
    return j == b.count - 1 ? s : HkStr.sub(s, 1, j + 1)
  }
  static trim(s) { HkStr.trimStart(HkStr.trimEnd(s)) }

  /// Rust `str::lines`.
  static lines(s) {
    var out = []
    var b = s.bytes
    var len = b.count
    var pos = 0
    while (pos < len) {
      var nl = HkStr.indexFrom(s, "\n", pos)
      if (nl >= 0) {
        var e = nl - 1
        if (e >= pos && b[e] == 13) e = e - 1
        out.add(e >= pos ? s[pos..e] : "")
        pos = nl + 1
      } else {
        out.add(s[pos..(len - 1)])
        break
      }
    }
    return out
  }

  static replace(s, from, to) {
    if (from == "" || s.indexOf(from) < 0) return s
    var out = []
    var pos = 0
    var n = s.bytes.count
    while (true) {
      var a = HkStr.indexFrom(s, from, pos)
      if (a < 0) break
      if (a > pos) out.add(s[pos..(a - 1)])
      out.add(to)
      pos = a + from.bytes.count
    }
    if (pos < n) out.add(s[pos..(n - 1)])
    return out.join("")
  }

  static split(s, sep) {
    var parts = []
    var pos = 0
    var n = s.bytes.count
    while (true) {
      var a = HkStr.indexFrom(s, sep, pos)
      if (a < 0) {
        parts.add(pos < n ? s[pos..(n - 1)] : "")
        return parts
      }
      parts.add(a > pos ? s[pos..(a - 1)] : "")
      pos = a + sep.bytes.count
    }
  }

  /// byte-wise "less than" (Rust `String::cmp`)
  static lt(a, b) {
    var x = a.bytes
    var y = b.bytes
    var n = x.count < y.count ? x.count : y.count
    for (i in 0...n) {
      if (x[i] != y[i]) return x[i] < y[i]
    }
    return x.count < y.count
  }

  static lower(s) {
    var o = []
    for (c in s.bytes) o.add(String.fromByte((c >= 65 && c <= 90) ? c + 32 : c))
    return o.join("")
  }

  // length of the valid UTF-8 sequence at 0-based i (>0), or -(bytes of maximal invalid prefix)
  static utf8At_(b, i) {
    var n = b.count
    var c = b[i]
    if (c < 0x80) return 1
    var need
    var lo
    var hi
    if (c >= 0xC2 && c <= 0xDF) {
      need = 1
      lo = 0x80
      hi = 0xBF
    } else if (c == 0xE0) {
      need = 2
      lo = 0xA0
      hi = 0xBF
    } else if (c == 0xED) {
      need = 2
      lo = 0x80
      hi = 0x9F
    } else if (c >= 0xE1 && c <= 0xEF) {
      need = 2
      lo = 0x80
      hi = 0xBF
    } else if (c == 0xF0) {
      need = 3
      lo = 0x90
      hi = 0xBF
    } else if (c >= 0xF1 && c <= 0xF3) {
      need = 3
      lo = 0x80
      hi = 0xBF
    } else if (c == 0xF4) {
      need = 3
      lo = 0x80
      hi = 0x8F
    } else {
      return -1
    }
    if (i + 1 >= n || b[i + 1] < lo || b[i + 1] > hi) return -1
    var k = 2
    while (k <= need) {
      if (i + k >= n || b[i + k] < 0x80 || b[i + k] > 0xBF) return -k
      k = k + 1
    }
    return need + 1
  }
  static isValidUtf8(s) {
    var b = s.bytes
    var i = 0
    var n = b.count
    while (i < n) {
      var l = HkStr.utf8At_(b, i)
      if (l < 0) return false
      i = i + l
    }
    return true
  }
  /// `String::from_utf8_lossy`
  static lossy(s) {
    var b = s.bytes
    var n = b.count
    var out = []
    var i = 0
    var from = 0
    while (i < n) {
      var l = HkStr.utf8At_(b, i)
      if (l > 0) {
        i = i + l
      } else {
        if (i > from) out.add(s[from..(i - 1)])
        out.add("\uFFFD")
        i = i - l
        from = i
      }
    }
    if (from == 0) return s
    if (from < n) out.add(s[from..(n - 1)])
    return out.join("")
  }

  /// Rust `usize::from_str` for ASCII digits: null on overflow.
  static parseUsize(digits) {
    var d = digits
    while (d.bytes.count > 0 && d[0] == "0") d = d[1..-1]
    if (d == "") return 0
    var n = d.bytes.count
    if (n > 20 || (n == 20 && HkStr.cmpDigits_(d, "18446744073709551615") > 0)) return null
    return Num.fromString(d)
  }
  static cmpDigits_(a, b) {
    for (i in 0...a.bytes.count) {
      var x = a.bytes[i]
      var y = b.bytes[i]
      if (x != y) return x < y ? -1 : 1
    }
    return 0
  }
}

/// Tiny non-negative bignum (base 1e7 limbs) used by the shortest-float printer.
class HkBig {
  construct fromNum(n) {
    _l = []
    if (n == 0) _l.add(0)
    while (n > 0) {
      var r = n % 10000000
      _l.add(r)
      n = (n - r) / 10000000
    }
  }
  limbs { _l }
  copy { 
    var c = HkBig.fromNum(0)
    c.setLimbs_(_l.toList)
    return c
  }
  setLimbs_(l) { _l = l }
  mulSmall(m) { // m <= 1e8
    var carry = 0
    for (i in 0..._l.count) {
      var v = _l[i] * m + carry
      var r = v % 10000000
      _l[i] = r
      carry = (v - r) / 10000000
    }
    while (carry > 0) {
      var r = carry % 10000000
      _l.add(r)
      carry = (carry - r) / 10000000
    }
    return this
  }
  mulPow2(k) {
    while (k >= 20) {
      mulSmall(1048576)
      k = k - 20
    }
    if (k > 0) mulSmall(2.pow(k))
    return this
  }
  mulPow10(k) {
    while (k >= 7) {
      mulSmall(10000000)
      k = k - 7
    }
    if (k > 0) mulSmall(10.pow(k))
    return this
  }
  cmp(o) {
    var a = _l
    var b = o.limbs
    var na = a.count
    while (na > 1 && a[na - 1] == 0) na = na - 1
    var nb = b.count
    while (nb > 1 && b[nb - 1] == 0) nb = nb - 1
    if (na != nb) return na < nb ? -1 : 1
    var i = na - 1
    while (i >= 0) {
      if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1
      i = i - 1
    }
    return 0
  }
  plus(o) {
    var r = HkBig.fromNum(0)
    var out = []
    var a = _l
    var b = o.limbs
    var n = a.count > b.count ? a.count : b.count
    var carry = 0
    for (i in 0...n) {
      var v = (i < a.count ? a[i] : 0) + (i < b.count ? b[i] : 0) + carry
      if (v >= 10000000) {
        v = v - 10000000
        carry = 1
      } else {
        carry = 0
      }
      out.add(v)
    }
    if (carry > 0) out.add(carry)
    r.setLimbs_(out)
    return r
  }
  minusInPlace(o) { // this >= o
    var a = _l
    var b = o.limbs
    var borrow = 0
    for (i in 0...a.count) {
      var v = a[i] - (i < b.count ? b[i] : 0) - borrow
      if (v < 0) {
        v = v + 10000000
        borrow = 1
      } else {
        borrow = 0
      }
      a[i] = v
    }
    return this
  }
}

/// Rust-compatible `f64` <-> text.
class HkNum {
  static isDigit_(c) { c >= 48 && c <= 57 }

  /// Rust `f64::from_str`; null when `s` is not a valid float literal.
  static parse(s) {
    var b = s.bytes
    var n = b.count
    var i = 0
    var neg = false
    if (n > 0 && (b[0] == 43 || b[0] == 45)) {
      neg = b[0] == 45
      i = 1
    }
    var body = HkStr.sub(s, i + 1, n)
    var low = HkStr.lower(body)
    if (low == "inf" || low == "infinity") return neg ? -HkNum.inf : HkNum.inf
    if (low == "nan") return HkNum.nan
    var bb = body.bytes
    var m = bb.count
    var p = 0
    var intDigits = 0
    while (p < m && HkNum.isDigit_(bb[p])) {
      p = p + 1
      intDigits = intDigits + 1
    }
    var fracDigits = 0
    var hasDot = false
    if (p < m && bb[p] == 46) {
      hasDot = true
      p = p + 1
      while (p < m && HkNum.isDigit_(bb[p])) {
        p = p + 1
        fracDigits = fracDigits + 1
      }
    }
    if (intDigits + fracDigits == 0) return null
    var mant = HkStr.sub(body, 1, p)
    var expo = 0
    var expText = null
    if (p < m) {
      if (bb[p] != 101 && bb[p] != 69) return null
      p = p + 1
      var q = p
      if (q < m && (bb[q] == 43 || bb[q] == 45)) q = q + 1
      var ds = 0
      while (q < m && HkNum.isDigit_(bb[q])) {
        q = q + 1
        ds = ds + 1
      }
      if (ds == 0 || q != m) return null
      expText = HkStr.sub(body, p + 1, m)
    }
    var v = HkNum.convert_(mant, hasDot, expText)
    return neg ? -v : v
  }

  // decimal text -> double; copes with the ranges where Num.fromString aborts
  static convert_(mant, hasDot, expText) {
    var lit = mant
    if (!hasDot) lit = lit + ".0"
    if (lit.endsWith(".")) lit = lit + "0"
    if (expText != null) lit = lit + "e" + expText
    var f = Fiber.new { Num.fromString(lit) }
    var v = f.try()
    if (f.error == null) return v
    // out of strtod's comfortable range: split the exponent
    var digits = mant.bytes.where {|c| c != 46 }.map {|c| String.fromByte(c) }.join("")
    var dot = mant.indexOf(".")
    var scale = dot < 0 ? 0 : mant.bytes.count - dot - 1
    var e = expText == null ? 0 : Num.fromString(expText) - scale
    var sig = Num.fromString(digits)
    if (sig == 0) return 0
    var mag = sig.log2 * 0.30102999566398120 + e // approx log10 of the value
    if (mag > 308.5) return HkNum.inf
    if (mag < -324.5) return 0
    // denormal / near-limit: two safe steps
    var up = Num.fromString(digits + ".0e" + (e + 200).toString)
    return up / HkNum.pow10_(200)
  }
  static pow10_(k) { Num.fromString("1e" + k.toString) }
  static inf { 1 / 0 }
  static nan { (0 / 0) }
  static isNaN(x) { x != x }

  // x > 0 finite -> [digits, pos] with x == 0.DIGITS * 10^pos (shortest, round-half-up like Rust)
  static shortest_(x) {
    var e = x.log2.floor
    while (2.pow(e) > x) e = e - 1
    while (2.pow(e + 1) <= x) e = e + 1
    var mant
    var exp
    if (e >= -1022) {
      exp = e - 52
      mant = x / 2.pow(exp)
    } else {
      exp = -1074
      mant = x / 2.pow(-1074)
    }
    var minus = 1
    var plus = 1
    var inclusive = mant % 2 == 0
    if (e >= -1022 && mant == 4503599627370496) { // 2^52: asymmetric gap
      mant = mant * 4
      plus = 2
      exp = exp - 2
    } else {
      mant = mant * 2
      exp = exp - 1
    }
    var big = HkBig.fromNum(mant)
    var bm = HkBig.fromNum(minus)
    var bp = HkBig.fromNum(plus)
    var scale = HkBig.fromNum(1)
    if (exp < 0) {
      scale.mulPow2(-exp)
    } else {
      big.mulPow2(exp)
      bm.mulPow2(exp)
      bp.mulPow2(exp)
    }
    var k = ((x.log2 * 0.30102999566398120).floor) - 1
    if (k >= 0) {
      scale.mulPow10(k)
    } else {
      big.mulPow10(-k)
      bm.mulPow10(-k)
      bp.mulPow10(-k)
    }
    // raise k until scale > mant+plus (or >= when exclusive)
    while (true) {
      var c = scale.cmp(big.plus(bp))
      if (c < 0 || (inclusive && c == 0)) {
        scale.mulSmall(10)
        k = k + 1
      } else break
    }
    big.mulSmall(10)
    bm.mulSmall(10)
    bp.mulSmall(10)
    var digits = []
    var down = false
    var up = false
    while (true) {
      var d = 0
      while (big.cmp(scale) >= 0) {
        big.minusInPlace(scale)
        d = d + 1
      }
      digits.add(d)
      var cd = big.cmp(bm)
      down = cd < 0 || (inclusive && cd == 0)
      var cu = scale.cmp(big.plus(bp))
      up = cu < 0 || (inclusive && cu == 0)
      if (down || up) break
      big.mulSmall(10)
      bm.mulSmall(10)
      bp.mulSmall(10)
    }
    if (up) {
      var roundUp = true
      if (down) roundUp = HkBig.fromNum(0).plus(big).mulSmall(2).cmp(scale) >= 0
      if (roundUp) {
        var i = digits.count - 1
        while (i >= 0) {
          if (digits[i] == 9) {
            digits[i] = 0
            i = i - 1
          } else {
            digits[i] = digits[i] + 1
            break
          }
        }
        if (i < 0) {
          digits.insert(0, 1)
          k = k + 1
          digits.removeAt(digits.count - 1)
        }
      }
    }
    // strip trailing zeros
    while (digits.count > 1 && digits[digits.count - 1] == 0) digits.removeAt(digits.count - 1)
    return [digits.join(""), k]
  }

  static intText_(x) { // integral 0 <= x < 2^53
    if (x == 0) return "0"
    var out = []
    while (x > 0) {
      var r = x % 10
      out.add(r.toString)
      x = (x - r) / 10
    }
    return out[-1..0].join("")
  }

  /// Rust `f64` Display: shortest round-trip digits, never scientific; `2.0` -> "2".
  static display(x) {
    if (x != x) return "NaN"
    if (x == 1 / 0) return "inf"
    if (x == -1 / 0) return "-inf"
    if (x == 0) return (1 / x < 0) ? "-0" : "0"
    var neg = x < 0
    if (neg) x = -x
    var out
    if (x < 1e15 && x == x.floor) {
      out = HkNum.intText_(x)
    } else {
      var r = HkNum.shortest_(x)
      var d = r[0]
      var pos = r[1]
      if (pos <= 0) {
        out = "0." + ("0" * (-pos)) + d
      } else if (pos >= d.count) {
        out = d + ("0" * (pos - d.count))
      } else {
        out = d[0..(pos - 1)] + "." + d[pos..-1]
      }
    }
    return neg ? "-" + out : out
  }

  /// Rust `f64` Debug (`1.0`, `1e16`, `1.5e-7`).
  static debug(x) {
    if (x != x) return "NaN"
    if (x == 1 / 0) return "inf"
    if (x == -1 / 0) return "-inf"
    if (x == 0) return (1 / x < 0) ? "-0.0" : "0.0"
    var neg = x < 0
    var ax = neg ? -x : x
    var out
    if (ax >= 1e16 || ax < 1e-4) {
      var r = HkNum.shortest_(ax)
      var d = r[0]
      out = d[0] + (d.count > 1 ? "." + d[1..-1] : "") + "e" + (r[1] - 1).toString
    } else {
      out = HkNum.display(ax)
      if (!out.contains(".")) out = out + ".0"
    }
    return neg ? "-" + out : out
  }

  static strDebug(s) {
    var o = ["\""]
    var b = s.bytes
    var i = 0
    var n = b.count
    while (i < n) {
      var c = b[i]
      if (c == 92) {
        o.add("\\\\")
      } else if (c == 34) {
        o.add("\\\"")
      } else if (c == 10) {
        o.add("\\n")
      } else if (c == 13) {
        o.add("\\r")
      } else if (c == 9) {
        o.add("\\t")
      } else if (c == 0) {
        o.add("\\0")
      } else if (c < 32 || c == 127) {
        o.add("\\u{" + HkNum.hex_(c) + "}")
      } else if (c == 0xC2 && i + 1 < n && b[i + 1] >= 0x80 && b[i + 1] <= 0x9F) {
        o.add("\\u{" + HkNum.hex_(b[i + 1]) + "}")
        i = i + 1
      } else {
        o.add(String.fromByte(c))
      }
      i = i + 1
    }
    o.add("\"")
    return o.join("")
  }
  static hex_(n) {
    var d = "0123456789abcdef"
    if (n < 16) return d[n]
    return d[(n / 16).floor] + d[n % 16]
  }
}
/// Value model helpers. String / Num / Bool are native, Array is a List,
/// Map is an `HkMap`.
class HkValue {
  /// "string" | "number" | "bool" | "array" | "map" (null for anything else)
  static typeName(v) {
    if (v is String) return "string"
    if (v is Num) return "number"
    if (v is Bool) return "bool"
    if (v is List) return "array"
    if (v is HkMap) return "map"
    return null
  }

  /// Rust `{:?}` of an HkValue (used verbatim in TypeMismatch messages)
  static debug(v) {
    if (v is String) return "String(" + HkNum.strDebug(v) + ")"
    if (v is Num) return "Number(" + HkNum.debug(v) + ")"
    if (v is Bool) return "Bool(%(v))"
    if (v is List) return "Array([" + v.map {|x| HkValue.debug(x) }.join(", ") + "])"
    var parts = []
    for (k in v.keys) parts.add(HkNum.strDebug(k) + ": " + HkValue.debug(v.get(k)))
    return "Map({" + parts.join(", ") + "})"
  }

  static clone(v) {
    if (v is List) return v.map {|x| HkValue.clone(x) }.toList
    if (v is HkMap) {
      var c = HkMap.new()
      for (k in v.keys) c.set(k, HkValue.clone(v.get(k)))
      return c
    }
    return v
  }

  static asString(v) {
    if (v is String) return v
    if (v is Num) return HkNum.display(v)
    if (v is Bool) return v.toString
    Fiber.abort(HkError.typeMismatch("string", HkValue.debug(v)))
  }
  static asNumber(v) {
    if (v is Num) return v
    Fiber.abort(HkError.typeMismatch("number", HkValue.debug(v)))
  }
  static asBool(v) {
    if (v is Bool) return v
    Fiber.abort(HkError.typeMismatch("bool", HkValue.debug(v)))
  }
}

/// Port of src/parser.rs (columns are byte offsets, like the Rust code).
class HkParser {
  static fail_(line, column, message) { Fiber.abort(HkError.parse(line, column, message)) }

  // scan state: [depth, inQuotes, escape]
  static scan_(st, s) {
    var depth = st[0]
    var inQuotes = st[1]
    var escape = st[2]
    for (c in s.bytes) {
      if (escape) {
        escape = false
      } else if (c == 92 && inQuotes) {
        escape = true
      } else if (c == 34) {
        inQuotes = !inQuotes
      } else if (c == 91 && !inQuotes) {
        depth = depth + 1
      } else if (c == 93 && !inQuotes) {
        depth = depth - 1
      }
    }
    st[0] = depth
    st[1] = inQuotes
    st[2] = escape
  }
  static netDepth_(s) {
    var st = [0, false, false]
    HkParser.scan_(st, s)
    return st[0]
  }

  static parseSimple_(s, line, column) {
    s = HkStr.trim(s)
    if (s == "") HkParser.fail_(line, column, "Empty value")
    var low = HkStr.lower(s)
    if (low == "true") return true
    if (low == "false") return false
    var n = HkNum.parse(s)
    if (n != null) return n
    var b = s.bytes
    var len = b.count
    if (len >= 2 && b[0] == 34 && b[len - 1] == 34) {
      var inner = HkStr.sub(s, 2, len - 1)
      if (!inner.contains("\\")) return inner
      var ib = inner.bytes
      var out = []
      var i = 0
      var il = ib.count
      while (i < il) {
        var c = ib[i]
        if (c == 92) {
          i = i + 1
          if (i < il) {
            var nx = ib[i]
            if (nx == 110) {
              out.add("\n")
            } else if (nx == 114) {
              out.add("\r")
            } else if (nx == 116) {
              out.add("\t")
            } else {
              out.add(String.fromByte(nx))
            }
          }
        } else {
          out.add(String.fromByte(c))
        }
        i = i + 1
      }
      return out.join("")
    }
    return s
  }

  static parseArrayInner_(inner, line, column) {
    var items = []
    var inQuotes = false
    var escape = false
    var depth = 0
    var start = 1
    var b = inner.bytes
    var flush = Fn.new {|stop|
      var t = HkStr.trim(HkStr.sub(inner, start, stop))
      var tb = t.bytes
      if (tb.count > 0 && tb[tb.count - 1] == 44) t = HkStr.trim(HkStr.sub(t, 1, tb.count - 1))
      if (t != "" && t.bytes[0] != 33) items.add(HkParser.parseValue_(t, line, column))
    }
    var i = 1
    while (i <= b.count) {
      var c = b[i - 1]
      if (escape) {
        escape = false
      } else if (c == 92 && inQuotes) {
        escape = true
      } else if (c == 34) {
        inQuotes = !inQuotes
      } else if (c == 91 && !inQuotes) {
        depth = depth + 1
      } else if (c == 93 && !inQuotes) {
        depth = depth - 1
      } else if ((c == 44 || c == 10) && !inQuotes && depth == 0) {
        flush.call(i - 1)
        start = i + 1
      }
      i = i + 1
    }
    flush.call(b.count)
    return items
  }

  static parseValue_(s, line, column) {
    s = HkStr.trim(s)
    if (s == "") HkParser.fail_(line, column, "Empty value")
    var b = s.bytes
    if (b[0] == 91 && b[b.count - 1] == 93 && HkParser.netDepth_(s) == 0) {
      return HkParser.parseArrayInner_(HkStr.sub(s, 2, b.count - 1), line, column)
    }
    return HkParser.parseSimple_(s, line, column)
  }

  static unquoteKey_(s) {
    s = HkStr.trim(s)
    var b = s.bytes
    if (b.count >= 2 && b[0] == 34 && b[b.count - 1] == 34) {
      return HkStr.replace(HkStr.sub(s, 2, b.count - 1), "\\\"", "\"")
    }
    return s
  }

  static insertNested_(map, keys, value) {
    var cur = map
    for (i in 0...(keys.count - 1)) {
      var key = keys[i]
      var entry = cur.get(key)
      if (!cur.has(key)) {
        entry = HkMap.new()
        cur.set(key, entry)
      }
      if (entry is HkMap) {
        cur = entry
      } else {
        Fiber.abort(HkError.keyConflict(key))
      }
    }
    cur.set(keys[-1], value)
  }

  static insertKey_(map, key, value) {
    var b = key.bytes
    if (key.contains(".") && b[0] != 46 && b[b.count - 1] != 46) {
      HkParser.insertNested_(map, HkStr.split(key, "."), value)
    } else {
      if (map.has(key)) Fiber.abort(HkError.keyConflict(key))
      map.set(key, value)
    }
  }

  static dashes_(s) {
    var n = 0
    for (c in s.bytes) {
      if (c != 45) break
      n = n + 1
    }
    return n
  }

  // lines[lo..hi] are 1-based (index == file line number); lines list is 0-based
  static parseMap_(level, lines, lo, hi) {
    var map = HkMap.new()
    var k = lo
    while (k <= hi) {
      var trimmed = HkStr.trimStart(lines[k - 1])
      if (trimmed == "" || trimmed.bytes[0] == 33) {
        k = k + 1
      } else {
        var dashCount = HkParser.dashes_(trimmed)
        if (dashCount == 0) HkParser.fail_(k, 1, "Expected key or map header")
        if (dashCount < level) break
        if (dashCount > level) {
          HkParser.fail_(k, 1, "Inconsistent nesting level: expected %(level) dash(es) (\"%("-" * level)\") at this depth, found %(dashCount) (\"%("-" * dashCount)\"). Nesting must increase by exactly one dash per level.")
        }
        var rest = HkStr.trimStart(HkStr.sub(trimmed, dashCount + 1, trimmed.bytes.count))
        if (rest == "" || rest.bytes[0] != 62) HkParser.fail_(k, dashCount + 1, "Expected '>' after dashes")
        var afterGt = HkStr.trimStart(HkStr.sub(rest, 2, rest.bytes.count))
        if (afterGt == "") HkParser.fail_(k, dashCount + 1, "Missing key after '>'")

        var arrow = afterGt.indexOf("=>")
        if (arrow >= 0) {
          var key = HkParser.unquoteKey_(HkStr.trim(arrow == 0 ? "" : afterGt[0..(arrow - 1)]))
          var valuePart = HkStr.trim(HkStr.sub(afterGt, arrow + 3, afterGt.bytes.count))
          if (key == "") HkParser.fail_(k, dashCount + 1, "Empty key")
          var valueCol = arrow + dashCount + 2

          if (valuePart != "" && valuePart.bytes[0] == 91 && HkParser.netDepth_(valuePart) > 0) {
            var buf = [valuePart]
            var st = [0, false, false]
            HkParser.scan_(st, valuePart)
            var j = k + 1
            while (st[0] > 0) {
              if (j > hi) HkParser.fail_(k, valueCol, "Unclosed array: reached end of section before a matching ']'")
              buf.add("\n")
              buf.add(lines[j - 1])
              HkParser.scan_(st, "\n")
              HkParser.scan_(st, lines[j - 1])
              j = j + 1
            }
            var text = buf.join("")
            var tb = text.bytes
            var last = tb.count
            while (last > 1 && tb[last - 1] != 93) last = last - 1
            var inner = HkStr.sub(text, 2, last - 1)
            HkParser.insertKey_(map, key, HkParser.parseArrayInner_(inner, k, valueCol))
            k = j
          } else {
            HkParser.insertKey_(map, key, HkParser.parseValue_(valuePart, k, valueCol))
            k = k + 1
          }
        } else {
          var key = HkParser.unquoteKey_(HkStr.trim(afterGt))
          if (key == "") HkParser.fail_(k, dashCount + 1, "Empty map key")
          var nextLevel = level + 1
          var j = k + 1
          while (j <= hi) {
            var st = HkStr.trimStart(lines[j - 1])
            if (st == "" || st.bytes[0] == 33) {
              j = j + 1
            } else {
              if (HkParser.dashes_(st) < nextLevel) break
              j = j + 1
            }
          }
          HkParser.insertKey_(map, key, HkParser.parseMap_(nextLevel, lines, k + 1, j - 1))
          k = j
        }
      }
    }
    return map
  }

  /// Parses `.hk` text; aborts with an HkError.
  static parseHk(input) {
    var lines = HkStr.lines(input)
    var n = lines.count
    var config = HkMap.new()
    var i = 1
    while (i <= n) {
      var line = HkStr.trimStart(lines[i - 1])
      if (line == "" || line.bytes[0] == 33) {
        i = i + 1
      } else if (line.bytes[0] == 91) {
        var close = line.indexOf("]")
        if (close < 0) HkParser.fail_(i, 1, "Unclosed section header")
        var name = HkStr.trim(HkStr.sub(line, 2, close))
        if (name == "") HkParser.fail_(i, close + 1, "Empty section name")
        var e = i + 1
        var depth = 0
        while (e <= n) {
          var nl = lines[e - 1]
          var t = HkStr.trimStart(nl)
          if (depth == 0 && t != "" && t.bytes[0] == 91) break
          depth = depth + HkParser.netDepth_(nl)
          e = e + 1
        }
        config.set(name, HkParser.parseMap_(1, lines, i + 1, e - 1))
        i = e
      } else {
        HkParser.fail_(i, 1, "Expected section header")
      }
    }
    return config
  }
}

/// Port of src/resolve.rs: paths, interpolation, mutation.
class HkResolve {
  // steps of `path`: list of [key, [indices]]; multi = chain of [n][m] on the read side
  static steps_(path, multi) {
    var b = path.bytes
    var n = b.count
    var steps = []
    var pos = 0
    while (pos < n) {
      var c = b[pos]
      if (c == 91 || c == 93 || c == 46) {
        pos = pos + 1
      } else {
        var s = pos
        while (pos < n && b[pos] != 91 && b[pos] != 93 && b[pos] != 46) pos = pos + 1
        var key = path[s..(pos - 1)]
        var idx = []
        while (true) {
          // [digits]
          if (pos < n && b[pos] == 91) {
            var q = pos + 1
            var d0 = q
            while (q < n && b[q] >= 48 && b[q] <= 57) q = q + 1
            if (q > d0 && q < n && b[q] == 93) {
              var num = HkStr.parseUsize(path[d0..(q - 1)])
              if (num != null) idx.add(num)
              pos = q + 1
              if (!multi) break
            } else {
              break
            }
          } else {
            break
          }
        }
        steps.add([key, idx])
      }
    }
    return steps
  }

  static indexInto_(v, indices) {
    for (i in indices) {
      if (!(v is List) || i >= v.count) return null
      v = v[i]
    }
    return v
  }

  /// Value at a dotted path or null. (`false` is a real value: use `== null` to test absence.)
  static getByPath(path, config) {
    var steps = HkResolve.steps_(path, true)
    if (steps.count == 0) return null
    var cur = config.get(steps[0][0])
    if (cur == null) return null
    cur = HkResolve.indexInto_(cur, steps[0][1])
    if (cur == null) return null
    for (i in 1...steps.count) {
      if (!(cur is HkMap)) return null
      cur = cur.get(steps[i][0])
      if (cur == null) return null
      cur = HkResolve.indexInto_(cur, steps[i][1])
      if (cur == null) return null
    }
    return cur
  }

  static getByKeys(config, keys) {
    if (keys.count == 0) return null
    var cur = config.get(keys[0])
    if (cur == null) return null
    for (i in 1...keys.count) {
      if (!(cur is HkMap)) return null
      cur = cur.get(keys[i])
      if (cur == null) return null
    }
    return cur
  }

  /// Mutation steps: list of [key, index-or-null]
  static parsePath(path) {
    var out = []
    for (st in HkResolve.steps_(path, false)) out.add([st[0], st[1].count > 0 ? st[1][0] : null])
    return out
  }

  static describe_(segs) {
    return segs.map {|s| s[1] != null ? "%(s[0])[%(HkNum.display(s[1]))]" : s[0] }.join(".")
  }

  static getenv_(name) {
    if (name == "" || name.contains("=") || name.contains("\0")) return ""
    var f = HkResolve.envLookup
    if (f == null) return ""
    var v = f.call(name)
    if (v == null || !(v is String) || !HkStr.isValidUtf8(v)) return ""
    return v
  }
  static envLookup { __env }
  static envLookup=(f) { __env = f }

  static resolveReference_(path, top, resolved, resolving) {
    if (resolving.contains(path)) Fiber.abort(HkError.cyclicReference(path))
    var raw = HkResolve.getByPath(path, top)
    if (raw == null) Fiber.abort(HkError.invalidReference(path))
    var cloned = HkValue.clone(raw)
    resolving.add(path)
    cloned = HkResolve.resolveValue_(cloned, top, resolved, resolving, path)
    resolving.removeAt(-1)
    return HkValue.asString(cloned)
  }

  static resolveValue_(v, top, resolved, resolving, path) {
    if (v is String) {
      if (!v.contains("${")) return v
      var out = []
      var pos = 0
      var last = 0
      var n = v.bytes.count
      while (true) {
        var s = HkStr.indexFrom(v, "${", pos)
        if (s < 0) break
        // `[^}]+` then `}`
        var e = HkStr.indexFrom(v, "}", s + 2)
        if (e < 0) break
        if (e == s + 2) {
          // empty name: `${}` can't match here, retry from the next byte
          pos = s + 1
          continue
        }
        var variable = v[(s + 2)..(e - 1)]
        if (s > last) out.add(v[last..(s - 1)])
        var repl
        if (variable.startsWith("env:")) {
          repl = HkResolve.getenv_(variable.bytes.count > 4 ? variable[4..-1] : "")
        } else {
          if (resolving.contains(variable)) Fiber.abort(HkError.cyclicReference(variable))
          repl = HkResolve.resolveReference_(variable, top, resolved, resolving)
        }
        out.add(repl)
        last = e + 1
        pos = e + 1
      }
      if (last < n) out.add(v[last..(n - 1)])
      return out.join("")
    } else if (v is List) {
      for (i in 0...v.count) {
        v[i] = HkResolve.resolveValue_(v[i], top, resolved, resolving, path + "[%(i)]")
      }
    } else if (v is HkMap) {
      HkResolve.resolveMap_(v, top, resolved, resolving, path)
    }
    return v
  }

  static resolveMap_(map, top, resolved, resolving, path) {
    for (key in map.keys.toList) {
      var newPath = path + "." + key
      if (!resolved.containsKey(newPath)) {
        resolving.add(newPath)
        map.set(key, HkResolve.resolveValue_(map.get(key), top, resolved, resolving, newPath))
        resolving.removeAt(-1)
        resolved[newPath] = true
      }
    }
  }

  /// Expands `${section.key}` / `${env:VAR}` in place; aborts with an HkError.
  static resolveInterpolations(config) {
    var top = HkValue.clone(config)
    var resolved = {}
    var resolving = []
    for (section in config.keys.toList) {
      var value = config.get(section)
      if (value is HkMap) HkResolve.resolveMap_(value, top, resolved, resolving, section)
    }
  }

  static setInMap_(map, segs, at, value, full) {
    var seg = segs[at]
    var isLast = at == segs.count - 1
    if (seg[1] == null && isLast) {
      map.set(seg[0], value)
      return
    }
    if (isLast) {
      var arr = map.get(seg[0])
      if (arr == null) Fiber.abort(HkError.missingField(HkResolve.describe_(full)))
      if (!(arr is List)) Fiber.abort(HkError.typeMismatch("array", HkValue.typeName(arr)))
      var i = seg[1]
      if (i < arr.count) {
        arr[i] = value
      } else if (i == arr.count) {
        arr.add(value)
      } else {
        Fiber.abort(HkError.missingField(HkResolve.describe_(full)))
      }
      return
    }
    var child
    if (seg[1] == null) {
      child = map.get(seg[0])
      if (child == null) {
        child = HkMap.new()
        map.set(seg[0], child)
      }
    } else {
      var arr = map.get(seg[0])
      if (arr == null) Fiber.abort(HkError.missingField(HkResolve.describe_(full)))
      if (!(arr is List)) Fiber.abort(HkError.typeMismatch("array", HkValue.typeName(arr)))
      if (seg[1] >= arr.count) Fiber.abort(HkError.missingField(HkResolve.describe_(full)))
      child = arr[seg[1]]
    }
    if (!(child is HkMap)) Fiber.abort(HkError.typeMismatch("map", HkValue.typeName(child)))
    HkResolve.setInMap_(child, segs, at + 1, value, full)
  }

  /// Sets the value at pre-split steps; aborts with an HkError.
  static setBySegments(config, segs, value) {
    if (segs.count == 0) Fiber.abort(HkError.invalidReference("<empty path>"))
    if (segs[0][1] != null) Fiber.abort(HkError.invalidReference(HkResolve.describe_(segs) + " (a top-level section cannot be indexed)"))
    if (segs.count == 1 && !(value is HkMap)) {
      Fiber.abort(HkError.typeMismatch("map (top-level entries are sections)", "%(HkValue.typeName(value))"))
    }
    HkResolve.setInMap_(config, segs, 0, value, segs)
  }
  static setByPath(config, path, value) { HkResolve.setBySegments(config, HkResolve.parsePath(path), value) }

  static removeInMap_(map, segs, at) {
    var seg = segs[at]
    if (at == segs.count - 1) {
      if (seg[1] == null) return map.remove(seg[0])
      var arr = map.get(seg[0])
      if (arr is List && seg[1] < arr.count) return [true, arr.removeAt(seg[1])]
      return [false, null]
    }
    var child = map.get(seg[0])
    if (child == null) return [false, null]
    if (seg[1] != null) {
      if (!(child is List) || seg[1] >= child.count) return [false, null]
      child = child[seg[1]]
    }
    if (child is HkMap) return HkResolve.removeInMap_(child, segs, at + 1)
    return [false, null]
  }

  /// Removes the value at pre-split steps. Returns [found, value].
  static removeBySegments(config, segs) {
    if (segs.count == 0 || segs[0][1] != null) return [false, null]
    return HkResolve.removeInMap_(config, segs, 0)
  }
  static removeByPath(config, path) { HkResolve.removeBySegments(config, HkResolve.parsePath(path)) }
}

/// Port of src/serialize.rs.
class HkSerialize {
  static value_(v) {
    if (v is String) {
      var plain = v == "" || v.contains(",") || v.contains(" ") || v.contains("]") || v.contains("\"") || v.contains("\n")
      if (plain) return "\"" + HkStr.replace(v, "\"", "\\\"") + "\""
      return v
    }
    if (v is Num) return HkNum.display(v)
    if (v is Bool) return v ? "true" : "false"
    if (v is List) return "[" + v.map {|x| HkSerialize.value_(x) }.join(", ") + "]"
    return "<map>"
  }

  static map_(map, level, out) {
    var prefix = ("-" * level) + " > "
    for (key in map.keys) {
      var value = map.get(key)
      if (value is HkMap) {
        out.add(prefix + key + "\n")
        HkSerialize.map_(value, level + 1, out)
      } else {
        out.add(prefix + key + " => " + HkSerialize.value_(value) + "\n")
      }
    }
  }

  /// `.hk` text for a document (key order preserved).
  static serializeHk(config) {
    var out = []
    for (section in config.keys) {
      var value = config.get(section)
      out.add("[" + section + "]\n")
      if (value is HkMap) HkSerialize.map_(value, 1, out)
      out.add("\n")
    }
    return HkStr.trimEnd(out.join(""))
  }
}

/// A parsed document (the `Config` object of the Lua library). Paths are
/// dotted strings (`"a.b[0]"`) or lists of keys (`["a", "b.c"]`).
class HkConfig {
  construct new_(cfg) {
    _cfg = cfg
  }
  /// The underlying ordered map (advanced use).
  raw { _cfg }

  static checkPath_(path) {
    if (!(path is String) && !(path is List)) {
      Fiber.abort("path must be a string like \"a.b[0]\" or a list of keys, got %(path.type)")
    }
    if (path is List) {
      for (k in path) {
        if (!(k is String)) Fiber.abort("path list items must be strings, got %(k.type)")
      }
    }
  }
  static display_(path) { path is List ? path.join(".") : path }
  static lookup_(cfg, path) {
    if (path is String) {
      if (path == "") return null
      return HkResolve.getByPath(path, cfg)
    }
    if (path.count == 0) return null
    return HkResolve.getByKeys(cfg, path)
  }
  static segments_(path) {
    if (path is String) return HkResolve.parsePath(path)
    return path.map {|k| [k, null] }.toList
  }
  static mapAt_(cfg, path) {
    if (path == null || path == "" || (path is List && path.count == 0)) return cfg
    var v = HkConfig.lookup_(cfg, path)
    return v is HkMap ? v : null
  }
  static withPath_(path, err) {
    var e = HkError.new_(err.variant, err.kind, HkConfig.display_(path) + ": " + err.display)
    return e
  }

  /// Plain Wren value at `path` (maps/arrays become Map/List), or `default` (null) when absent.
  get(path) { get(path, null) }
  get(path, default) {
    HkConfig.checkPath_(path)
    var v = HkConfig.lookup_(_cfg, path)
    if (v == null) return default
    return HkConvert.fromHk_(v)
  }
  /// Like `get` but aborts with "missing field: <path>".
  expect(path) {
    HkConfig.checkPath_(path)
    var v = HkConfig.lookup_(_cfg, path)
    if (v == null) Fiber.abort("missing field: " + HkConfig.display_(path))
    return HkConvert.fromHk_(v)
  }
  has(path) {
    HkConfig.checkPath_(path)
    return HkConfig.lookup_(_cfg, path) != null
  }
  /// "string" | "number" | "bool" | "array" | "map", or null if absent.
  typeOf(path) {
    HkConfig.checkPath_(path)
    var v = HkConfig.lookup_(_cfg, path)
    return v == null ? null : HkValue.typeName(v)
  }

  typed_(path, default, fn) {
    HkConfig.checkPath_(path)
    var v = HkConfig.lookup_(_cfg, path)
    if (v == null) return default
    var f = Fiber.new { fn.call(v) }
    var r = f.try()
    if (f.error == null) return r
    if (f.error is HkError) Fiber.abort(HkConfig.withPath_(path, f.error))
    Fiber.abort(f.error)
  }
  getString(path) { getString(path, null) }
  getString(path, default) { typed_(path, default) {|v| HkValue.asString(v) } }
  getNumber(path) { getNumber(path, null) }
  getNumber(path, default) { typed_(path, default) {|v| HkValue.asNumber(v) } }
  getBool(path) { getBool(path, null) }
  getBool(path, default) { typed_(path, default) {|v| HkValue.asBool(v) } }

  /// Key count of the map at `path` / element count of the array (no path = number of sections); null otherwise.
  count { _cfg.count }
  len() { len(null) }
  len(path) {
    if (path != null) HkConfig.checkPath_(path)
    var m = HkConfig.mapAt_(_cfg, path)
    if (m != null) return m.count
    if (path != null) {
      var v = HkConfig.lookup_(_cfg, path)
      if (v is List) return v.count
    }
    return null
  }
  /// Keys of the map at `path` in file order (no path = section names), or null.
  keys() { keys(null) }
  keys(path) {
    if (path != null) HkConfig.checkPath_(path)
    var m = HkConfig.mapAt_(_cfg, path)
    return m == null ? null : m.keys.toList
  }
  sections { _cfg.keys.toList }

  /// Whole document as nested plain Maps/Lists (map order is not preserved - use `keys`).
  toMap { HkConvert.fromHk_(_cfg) }

  /// Expands `${section.key}` / `${env:NAME}` in place; returns `this`. Aborts with an HkError.
  resolve() {
    HkResolve.resolveInterpolations(_cfg)
    return this
  }

  /// Sets `path` to `value` (null deletes). Missing sections/maps are created; returns `this`.
  set(path, value) {
    HkConfig.checkPath_(path)
    var segs = HkConfig.segments_(path)
    if (value == null) {
      HkResolve.removeBySegments(_cfg, segs)
      return this
    }
    var f = Fiber.new {
      var hv = HkConvert.toHk_(value, 0)
      HkResolve.setBySegments(_cfg, segs, hv)
    }
    f.try()
    if (f.error == null) return this
    if (f.error is HkError) Fiber.abort(HkConfig.withPath_(path, f.error))
    Fiber.abort(f.error)
  }
  /// Removes the value at `path`; returns whether something was removed.
  delete(path) {
    HkConfig.checkPath_(path)
    return HkResolve.removeBySegments(_cfg, HkConfig.segments_(path))[0]
  }
  clone() { HkConfig.new_(HkValue.clone(_cfg)) }
  serialize() { HkSerialize.serializeHk(_cfg) }
  toString { serialize() }
}

/// HkValue <-> plain Wren values.
class HkConvert {
  static fromHk_(v) {
    if (v is List) return v.map {|x| HkConvert.fromHk_(x) }.toList
    if (v is HkMap) {
      var m = {}
      for (k in v.keys) m[k] = HkConvert.fromHk_(v.get(k))
      return m
    }
    return v
  }
  static fail_(msg) { Fiber.abort(HkError.new_("Type", "type", msg)) }

  static toHk_(v, depth) {
    if (depth > 128) HkConvert.fail_("nesting deeper than 128 levels (cyclic value?)")
    if (v is Bool) return v
    if (v is Num) {
      if (v != v || v == 1 / 0 || v == -1 / 0) HkConvert.fail_("NaN and infinity cannot be stored in a .hk file")
      return v
    }
    if (v is String) return HkStr.lossy(v)
    if (v is List) return v.map {|x| HkConvert.toHk_(x, depth + 1) }.toList
    if (v is HkMap) return HkValue.clone(v)
    if (v is Map) return HkConvert.mapToHk_(v, depth)
    HkConvert.fail_("cannot store a %(v.type) in a .hk file")
  }

  static mapToHk_(m, depth) {
    var keys = []
    for (k in m.keys) {
      if (!(k is String)) HkConvert.fail_("map keys must be strings, found a %(k.type) key")
      keys.add(k)
    }
    keys.sort {|a, b| HkStr.lt(a, b) }
    var out = HkMap.new()
    for (k in keys) out.set(HkStr.lossy(k), HkConvert.toHk_(m[k], depth + 1))
    return out
  }

  static toConfig_(m) {
    if (!(m is Map)) HkConvert.fail_("a map of sections is required, got %(m.type)")
    var keys = []
    for (k in m.keys) {
      if (!(k is String)) HkConvert.fail_("section names must be strings, found a %(k.type) key")
      var v = m[k]
      if (v is List) HkConvert.fail_("section '%(k)' must be a map, found an array")
      if (!(v is Map)) HkConvert.fail_("section '%(k)' must be a map, found %(v.type)")
      keys.add(k)
    }
    keys.sort {|a, b| HkStr.lt(a, b) }
    var cfg = HkMap.new()
    for (k in keys) cfg.set(HkStr.lossy(k), HkConvert.mapToHk_(m[k], 1))
    return cfg
  }
}

/// Entry point.
class Hk {
  static VERSION { "4.0.0" }

  static parseRaw_(text, opts) {
    if (!(text is String)) Fiber.abort("bad argument #1 (string expected, got %(text.type))")
    var cfg = HkParser.parseHk(HkStr.lossy(text))
    if (opts != null && opts.containsKey("resolve") && opts["resolve"]) HkResolve.resolveInterpolations(cfg)
    return HkConfig.new_(cfg)
  }

  /// Parses `.hk` text. `opts`: `{"resolve": true}` expands `${...}` right away.
  /// Aborts with an HkError on bad input (catch with `Fiber.try`, or use `tryParse`).
  static parse(text) { parseRaw_(text, null) }
  static parse(text, opts) { parseRaw_(text, opts) }

  /// Like `parse` but returns the HkError instead of aborting: `var r = Hk.tryParse(t); if (r is HkError) ...`
  static tryParse(text) { tryParse(text, null) }
  static tryParse(text, opts) {
    var f = Fiber.new { Hk.parseRaw_(text, opts) }
    var r = f.try()
    if (f.error == null) return r
    if (f.error is HkError) return f.error
    Fiber.abort(f.error)
  }

  /// An empty document.
  static new() { HkConfig.new_(HkMap.new()) }

  /// Builds a document from `{ "section": { "key": value } }` (keys are emitted alphabetically).
  static fromMap(m) {
    var f = Fiber.new { HkConvert.toConfig_(m) }
    var r = f.try()
    if (f.error == null) return HkConfig.new_(r)
    Fiber.abort(f.error)
  }

  static isConfig(x) { x is HkConfig }

  /// Lookup used for `${env:NAME}`: a function `Fn.new {|name| value-or-null }`.
  /// Wren has no environment access of its own, so embedders (or
  /// `HkFile.useProcessEnv()` on Linux) provide it; without one `${env:X}` is "".
  static envLookup=(f) { HkResolve.envLookup = f }
  static envLookup { HkResolve.envLookup }

  /// Parse straight into plain Maps/Lists.
  static decode(text) { parse(text).toMap }
  static decode(text, opts) { parse(text, opts).toMap }
  /// Serialise `{ "section": { ... } }` to `.hk` text.
  static encode(m) { fromMap(m).serialize() }
}
