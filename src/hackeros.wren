import "./shell" for Shell
import "./sys" for Sys

class HackerOS {
  // wspólna końcówka większości edycji live-build
  static lbBuild() { lbBuild("forky", " --security false") }
  static lbBuild(dist, security) {
    Shell.sh("sudo lb clean --purge")
    Shell.sh("lb config --distribution %(dist) --architectures amd64 " +
       "--apt-options \"--allow-unauthenticated --yes\" --firmware-chroot true" + security +
       " --debootstrap-options \"--include=gnupg\"")
    Shell.sh("sudo lb build")
  }

  static forkyLink { "sudo ln -sf /usr/share/debootstrap/scripts/sid /usr/share/debootstrap/scripts/forky" }

  // ── wspólne kroki edycji budowanych przez hackeros-builder ──

  // wstawia token do "-> token => ..." w config.hk (albo dopisuje sekcję [auth])
  static setToken(path, token) {
    var parts = Shell.read(path).split("->")
    var out = parts[0]
    var count = 0
    var spaces = " \t\n\r\x0b\x0c"
    for (i in 1...parts.count) {
      var seg = parts[i]
      var a = seg.trimStart(spaces)
      var replaced = false
      if (a.startsWith("token")) {
        var b = Shell.slice(a, 5, a.bytes.count).trimStart(spaces)
        if (b.startsWith("=>")) {
          var rest = Shell.slice(b, 2, b.bytes.count)
          var nl = rest.indexOf("\n")
          var tail = nl < 0 ? "" : Shell.slice(rest, nl, rest.bytes.count)
          seg = Shell.slice(seg, 0, seg.bytes.count - rest.bytes.count) + " " + token + tail
          replaced = true
        }
      }
      if (replaced) count = count + 1
      out = out + "->" + seg
    }
    if (count == 0) {
      Shell.err("Ostrzezenie: nie znaleziono linii '-> token =>' w " + path + " - dopisuje sekcje [auth].\n")
      out = out + "\n[auth]\n-> token => " + token + "\n"
    }
    Shell.write(path, out)
  }

  static moveBranding() {
    var dir = "config/includes.chroot_after_packages/etc/calamares"
    var src = dir + "/branding/debian"
    if (Shell.exists(src)) {
      Shell.shA("mkdir -p config/installer-branding", true)
      Shell.shA("cp -f " + Shell.quote(src + "/debian-logo.png") + " config/installer-branding/", true)
      Shell.shA("cp -f " + Shell.quote(src + "/welcome.png") + " config/installer-branding/", true)
    } else {
      Shell.err("Ostrzezenie: brak " + src + " -- instalator dostanie wygenerowany branding.\n")
    }
    if (Shell.exists(dir)) {
      Shell.shA("rm -rf " + Shell.quote(dir))
      System.write("Usunieto katalog: " + dir + "\n")
    }
  }

  static buildTarget() {
    var t = Shell.env("HACKEROS_BUILD_TARGET", "")
    if (t == "") t = "all"
    if (t != "all" && t != "cloud" && t != "iso") {
      Shell.die("Blad: HACKEROS_BUILD_TARGET=" + t + " nie jest prawidlowe (oczekiwano: all / cloud / iso).\n")
    }
    return t
  }

  static hasBuilder { Shell.run("command -v hackeros-builder >/dev/null 2>&1") }

  // Delegaty, żeby skrypty edycji mogły używać jednej klasy.
  static sh(cmd) { Shell.sh(cmd) }
  static sh(cmd, allowFail) { Shell.sh(cmd, allowFail) }
  static shA(cmd) { Shell.shA(cmd) }
  static shA(cmd, allowFail) { Shell.shA(cmd, allowFail) }
}
