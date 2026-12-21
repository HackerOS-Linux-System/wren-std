import "../sys" for Sys
import "../fs" for Fs
import "../path" for Path
import "os" for Process

var dir = Path.dirname(Process.allArguments[1])
var runner = Sys.selfExe()
var files = Fs.list(dir).where {|n| n.endsWith("_test.wren") }.toList
var failed = 0
for (f in files) {
  System.print("\n## %(f)")
  var code = Sys.call([runner, Path.join(dir, f)])
  if (code != 0) failed = failed + 1
}
System.print("\n%(files.count) plików testowych, %(failed) z błędami")
Sys.exit(failed == 0 ? 0 : 1)
