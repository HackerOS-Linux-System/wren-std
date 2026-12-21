import "json" for JSON
import "./sys" for Sys

class Net {
  static base_ { ["curl", "-fsSL", "--retry", "2", "--connect-timeout", "20"] }

  static headers_(headers) {
    var out = []
    if (headers != null) for (h in headers) out = out + ["-H", h]
    return out
  }

  static get(url) { get(url, null) }
  static get(url, headers) {
    var r = Sys.run(base_ + headers_(headers) + ["--", url], 0, true, true)
    return r[0] == 0 ? r[1] : null
  }

  static getJson(url) { getJson(url, null) }
  static getJson(url, headers) {
    var body = get(url, headers)
    if (body == null) return null
    var f = Fiber.new { JSON.decode(body) }
    var data = f.try()
    return f.error == null ? data : null
  }

  static download(url, dest) { download(url, dest, null) }
  static download(url, dest, headers) {
    return Sys.run(base_ + headers_(headers) + ["-o", dest, "--", url], 0, false, true)[0] == 0
  }
}
