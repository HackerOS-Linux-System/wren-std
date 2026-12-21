import "./sys" for Sys

class Term {
  static enabled {
    if (__enabled == null) {
      var noColor = Sys.getenv("NO_COLOR")
      var term = Sys.getenv("TERM")
      __enabled = (noColor == null || noColor == "") && term != null && term != "dumb" &&
                  Sys.call(["test", "-t", "1"]) == 0
    }
    return __enabled
  }
  static enabled=(value) { __enabled = value }

  static paint(code, text) { enabled ? "\x1b[%(code)m%(text)\x1b[0m" : text.toString }

  static bold(t) { paint("1", t) }
  static dim(t) { paint("2", t) }
  static red(t) { paint("31", t) }
  static green(t) { paint("32", t) }
  static yellow(t) { paint("33", t) }
  static blue(t) { paint("34", t) }
  static magenta(t) { paint("35", t) }
  static cyan(t) { paint("36", t) }

  static info(message) { System.print("[INFO]  " + message) }
  static warn(message) { System.print(yellow("[UWAGA] ") + message) }
  static error(message) { Sys.err(red("[BŁĄD]  ") + message + "\n") }
  static success(message) { System.print(green("[OK]    ") + message) }
  static step(message) { System.print("\n" + bold("=== " + message + " ===")) }

  // Wypisuje błąd i kończy proces kodem 1.
  static die(message) {
    error(message)
    Sys.exit(1)
  }
}
