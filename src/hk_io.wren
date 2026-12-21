import "io" for File
import "./sys" for Sys
import "./hk" for Hk, HkError, HkStr, HkParser, HkResolve, HkSerialize, HkConfig

class HkFile {
  // Raw file text (aborts with an io HkError)
  static read(path) {
    var f = Fiber.new { File.read(path) }
    var r = f.try()
    if (f.error != null) {
      Fiber.abort(HkError.io("%(f.error) (%(path))"))
    }
    return r
  }

  /// Reads and parses a file. Like the Rust version, `\r\n` becomes `\n` and invalid UTF-8
  /// is an io error. Aborts with an HkError; for a parse error render it with
  /// `err.render(HkFile.read(path))`.
  static parseFile(path) { parseFile(path, null) }
  static parseFile(path, opts) {
    var data = HkFile.read(path)
    if (!HkStr.isValidUtf8(data)) Fiber.abort(HkError.io("stream did not contain valid UTF-8"))
    var norm = HkStr.lines(data).map {|l| l + "\n" }.join("")
    return Hk.parse(norm, opts)
  }

  /// Like `parseFile` but returns the HkError instead of aborting.
  static tryParseFile(path) { tryParseFile(path, null) }
  static tryParseFile(path, opts) {
    var f = Fiber.new { HkFile.parseFile(path, opts) }
    var r = f.try()
    if (f.error == null) return r
    if (f.error is HkError) return f.error
    Fiber.abort(f.error)
  }

  /// Writes the document to `path` (key order preserved, no trailing newline, as in Rust).
  static write(cfg, path) {
    var text = cfg.serialize()
    var f = Fiber.new {
      File.create(path) {|file| file.writeBytes(text) }
    }
    f.try()
    if (f.error != null) Fiber.abort(HkError.io("%(f.error) (%(path))"))
  }

  /// Podpina `${env:NAME}` pod prawdziwe środowisko procesu (std/sys; uwzględnia
  /// Sys.setenv/unsetenv). Zawsze zwraca true.
  static useProcessEnv() {
    Hk.envLookup = Fn.new {|name|
      var ok = name.count > 0
      for (b in name.bytes) {
        var alpha = (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 95
        if (!(alpha || (b >= 48 && b <= 57))) ok = false
      }
      return ok ? Sys.getenv(name) : null
    }
    return true
  }
}
