import "./sys" for Sys

class Testing {
  construct new(name) {
    _name = name
    _passed = 0
    _failed = []
    _current = null
  }

  test(title, body) {
    _current = title
    var fiber = Fiber.new { body.call() }
    fiber.try()
    if (fiber.error == null) {
      _passed = _passed + 1
      System.print("  ok   %(title)")
    } else {
      _failed.add([title, fiber.error.toString])
      System.print("  FAIL %(title)\n       %(fiber.error)")
    }
  }

  // ── asercje ──
  assertEq(actual, expected) { assertEq(actual, expected, null) }
  assertEq(actual, expected, message) {
    if (!Testing.equal(actual, expected)) {
      Fiber.abort("%(message == null ? "" : message + ": ")oczekiwano %(Testing.show(expected)), jest %(Testing.show(actual))")
    }
  }
  assertTrue(value) { assertEq(value, true) }
  assertFalse(value) { assertEq(value, false) }
  assertNull(value) { assertEq(value, null) }
  assertContains(text, part) {
    if (!text.contains(part)) Fiber.abort("'%(text)' nie zawiera '%(part)'")
  }
  // [fn] musi przerwać fiber; [part] (opcjonalnie) musi wystąpić w komunikacie.
  assertAborts(fn, part) {
    var f = Fiber.new { fn.call() }
    f.try()
    if (f.error == null) Fiber.abort("oczekiwano przerwania, a kod się wykonał")
    if (part != null && !f.error.toString.contains(part)) {
      Fiber.abort("komunikat błędu '%(f.error)' nie zawiera '%(part)'")
    }
  }

  failed { _failed.count }
  passed { _passed }

  done() {
    System.print("\n%(_name): %(_passed) ok, %(_failed.count) niepowodzeń")
    if (_failed.count > 0) Sys.exit(1)
  }

  // ── pomocnicze ──
  static equal(a, b) {
    if (a is List && b is List) {
      if (a.count != b.count) return false
      for (i in 0...a.count) if (!equal(a[i], b[i])) return false
      return true
    }
    if (a is Map && b is Map) {
      if (a.count != b.count) return false
      for (k in a.keys) {
        if (!b.containsKey(k) || !equal(a[k], b[k])) return false
      }
      return true
    }
    return a == b
  }

  static show(v) {
    if (v is String) return "\"%(v)\""
    if (v is List) return "[" + v.map {|x| show(x) }.join(", ") + "]"
    if (v is Map) {
      var parts = []
      for (k in v.keys) parts.add("%(show(k)): %(show(v[k]))")
      return "{" + parts.join(", ") + "}"
    }
    return v.toString
  }
}
