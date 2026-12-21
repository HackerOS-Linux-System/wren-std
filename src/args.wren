import "os" for Process

class ArgsResult {
  construct new_() {
    _flags = {}
    _options = {}
    _positionals = []
    _unknown = []
    _error = null
  }
  flags { _flags }
  options { _options }
  positionals { _positionals }
  unknown { _unknown }
  error { _error }
  error=(v) { _error = v }

  flag(name) { _flags.containsKey(name) && _flags[name] }
  has(name) { flag(name) || _options.containsKey(name) }
  option(name) { _options.containsKey(name) ? _options[name] : null }
  option(name, fallback) { _options.containsKey(name) ? _options[name] : fallback }
}

class Args {
  // Argumenty skryptu (bez "wren" i ścieżki skryptu).
  static argv {
    var all = Process.allArguments
    return all.count > 2 ? all[2..-1] : []
  }

  static parse(argv, spec) {
    var res = ArgsResult.new_()
    var flags = spec.containsKey("flags") ? spec["flags"] : []
    var options = spec.containsKey("options") ? spec["options"] : []
    var short = spec.containsKey("short") ? spec["short"] : {}
    var allowUnknown = spec.containsKey("allowUnknown") && spec["allowUnknown"]
    for (f in flags) res.flags[f] = false

    var i = 0
    var onlyPositional = false
    while (i < argv.count) {
      var a = argv[i]
      i = i + 1
      if (onlyPositional || a == "-" || !a.startsWith("-")) {
        res.positionals.add(a)
        continue
      }
      if (a == "--") {
        onlyPositional = true
        continue
      }
      if (a.startsWith("--")) {
        var body = a[2..-1]
        var eq = body.indexOf("=")
        var name = eq < 0 ? body : body[0...eq]
        var inline = eq < 0 ? null : body[(eq + 1)..-1]
        if (flags.contains(name)) {
          if (inline != null) return fail_(res, "opcja --%(name) nie przyjmuje wartości")
          res.flags[name] = true
        } else if (options.contains(name)) {
          if (inline == null) {
            if (i >= argv.count) return fail_(res, "opcja --%(name) wymaga wartości")
            inline = argv[i]
            i = i + 1
          }
          res.options[name] = inline
        } else if (allowUnknown) {
          res.unknown.add(a)
          if (inline != null) res.options[name] = inline
        } else {
          return fail_(res, "nieznana opcja --%(name)")
        }
        continue
      }
      // skróty: -v, -vo X, -oX
      var chars = a[1..-1]
      var j = 0
      var count = chars.count
      while (j < count) {
        var c = chars[j]
        j = j + 1
        var target = short.containsKey(c) ? short[c] : null
        if (target == null) {
          if (allowUnknown) {
            res.unknown.add("-" + c)
            continue
          }
          return fail_(res, "nieznana opcja -%(c)")
        }
        if (flags.contains(target)) {
          res.flags[target] = true
        } else if (options.contains(target)) {
          var value = null
          if (j < count) {
            value = chars[j..-1]
            j = count
          } else {
            if (i >= argv.count) return fail_(res, "opcja -%(c) wymaga wartości")
            value = argv[i]
            i = i + 1
          }
          res.options[target] = value
        } else {
          return fail_(res, "skrót -%(c) wskazuje nieznaną opcję %(target)")
        }
      }
    }
    return res
  }

  static fail_(res, message) {
    res.error = message
    return res
  }
}
