import "io" for Stdin
import "../../hk" for Hk, HkError, HkMap, HkStr, HkNum, HkValue, HkParser, HkResolve, HkSerialize

var HEX = "0123456789abcdef"
var hex = Fn.new {|s|
  var o = []
  for (b in s.bytes) o.add(HEX[(b / 16).floor] + HEX[b % 16])
  return o.join("")
}
var unhex = Fn.new {|h|
  var o = []
  var i = 0
  while (i + 1 < h.count) {
    o.add(String.fromByte(Num.fromString("0x" + h[i..(i + 1)])))
    i = i + 2
  }
  return o.join("")
}

// fixed environment used by the parity harness
HkResolve.envLookup = Fn.new {|n|
  if (n == "HKT_A") return "alpha"
  if (n == "HKT_B") return "b e t a"
  return null
}

var out = []
var dumpVal
dumpVal = Fn.new {|path, v|
  if (v is String) {
    out.add("V\t%(path)\tstring\t%(hex.call(v))\n")
  } else if (v is Num) {
    out.add("V\t%(path)\tnumber\t%(HkNum.display(v))\n")
  } else if (v is Bool) {
    out.add("V\t%(path)\tbool\t%(v)\n")
  } else if (v is List) {
    out.add("V\t%(path)\tarray\t%(v.count)\n")
    for (i in 0...v.count) dumpVal.call("%(path)[%(i)]", v[i])
  } else {
    out.add("V\t%(path)\tmap\t%(v.count)\n")
    for (k in v.keys) dumpVal.call("%(path)/%(hex.call(k))", v.get(k))
  }
}
var dumpCfg = Fn.new {|tag, cfg|
  out.add(tag + "\n")
  for (k in cfg.keys) dumpVal.call(hex.call(k), cfg.get(k))
  out.add("S\t%(hex.call(HkSerialize.serializeHk(cfg)))\n")
}
var dumpErr = Fn.new {|e, src|
  var l = e.line == null ? -1 : e.line
  var c = e.column == null ? -1 : e.column
  out.add("E\t%(e.kind)\t%(l)\t%(c)\t%(hex.call(e.display))\n")
  out.add("R\t%(hex.call(e.render(src)))\n")
}
var attempt = Fn.new {|fn|
  var f = Fiber.new(fn)
  var r = f.try()
  if (f.error == null) return [true, r]
  if (f.error is HkError) return [false, f.error]
  Fiber.abort(f.error)
}

// wren_cli: stdin must be a pipe (`cat cases.txt | wren dump.wren`); EOF raises "Stdin was closed."
var readLine = Fn.new {
  var f = Fiber.new { Stdin.readLine() }
  var r = f.try()
  return f.error == null ? r : null
}

while (true) {
  var line = readLine.call()
  if (line == null) break
  if (line == "") continue
  out = []
  var tab = line.indexOf("\t")
  var th = tab < 0 ? line : (tab == 0 ? "" : line[0..(tab - 1)])
  var ph = tab < 0 ? "" : (tab + 1 >= line.bytes.count ? "" : line[(tab + 1)..-1])
  var text = HkStr.lossy(unhex.call(th))
  var paths = []
  for (h in HkStr.split(ph, ",")) {
    if (h != "") paths.add(HkStr.lossy(unhex.call(h)))
  }
  var r = attempt.call { HkParser.parseHk(text) }
  if (!r[0]) {
    dumpErr.call(r[1], text)
  } else {
    var cfg = r[1]
    dumpCfg.call("OK", cfg)
    for (p in paths) {
      out.add("Q\t%(hex.call(p))\n")
      var v = HkResolve.getByPath(p, cfg)
      if (v == null) {
        out.add("q\tNONE\n")
      } else {
        dumpVal.call("q", v)
      }
      var segs = HkResolve.parsePath(p)
      var d = []
      for (s in segs) d.add("%(hex.call(s[0])):%(s[1] != null ? HkNum.display(s[1]) : "-")")
      out.add("P\t%(d.join(","))\n")
    }
    var rc = HkValue.clone(cfg)
    var rr = attempt.call { HkResolve.resolveInterpolations(rc) }
    if (rr[0]) {
      dumpCfg.call("RESOLVED", rc)
    } else {
      dumpErr.call(rr[1], text)
    }
    for (p in paths) {
      var m = HkValue.clone(cfg)
      var sr = attempt.call { HkResolve.setByPath(m, p, "NEW") }
      if (sr[0]) {
        dumpCfg.call("SET\t%(hex.call(p))", m)
      } else {
        out.add("SETERR\t%(hex.call(p))\t")
        dumpErr.call(sr[1], "")
      }
      var dd = HkValue.clone(cfg)
      var rm = HkResolve.removeByPath(dd, p)
      out.add("DEL\t%(hex.call(p))\t%(rm[0])\n")
      dumpCfg.call("AFTERDEL", dd)
    }
  }
  out.add("=====\n")
  System.write(out.join(""))
}
