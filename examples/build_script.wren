import "../shell" for Shell
import "../term" for Term
import "../args" for Args
import "../sys" for Sys
import "../fs" for Fs
import "../semver" for Semver

var args = Args.parse(Args.argv, {
  "flags": ["verbose"], "options": ["out"], "short": {"v": "verbose", "o": "out"}
})
if (args.error != null) Term.die(args.error)

var out = args.option("out", "/tmp/std-example-out")
Term.step("Przygotowanie %(out)")
Fs.mkdirp(out)

Term.info("git: %(Sys.output(["git", "--version"]))".trimEnd("\n"))
Shell.sh("echo budowanie w " + Shell.quote(out))

var v = "1.4.2"
Term.info("%(v) spełnia ^1.2.0: %(Semver.satisfies(v, "^1.2.0"))")
Term.success("gotowe")
