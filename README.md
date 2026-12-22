# wren-std — biblioteka standardowa Wren dla HackerOS

Wspólny kod dla skryptów HackerOS (`build.wren`, `test.wren`, `build/*`), Hacker Mode
(skrypty sesji). Instalowana menedżerem pakietów **Dirt** ([wren-package](https://github.com/joshgoebel/wren-package)). Czysty Wren, działa na zwykłym
[wren-console](https://github.com/joshgoebel/wren-console) (pakiet hpm `wren`) — **bez łatek
i bez natywnych modułów**. Zastępuje:

| było | jest |
|---|---|
| `HackerOS/lib/hk.wren` (klasa `Hk`: `sh`, `capture`, `quote`, …) | `std/shell` (`Shell`) + `std/hackeros` (`HackerOS`) |
| `Hacker-Mode/tools/wren-hm` (natywny moduł `sys`) | `std/sys` (`Sys`, to samo API, czysty Wren) |
| `HackerOS/tools/wren/install-wren.sh` | pakiet hpm `wren` |
| `hk-parser/wren/` (port parsera `.hk`) | `std/hk` + `std/hk_io` |

## Instalacja (Dirt = wren-package)

```sh
hpm install wren dirt            # interpreter + Dirt
dirt init                        # tworzy package.wren (z zależnością od std)
dirt install                     # klonuje zależności do wren_modules/
```

`package.wren` projektu:

```wren
import "wren-package" for WrenPackage, Dependency

class Package is WrenPackage {
  construct new() {}
  name { "moj-projekt" }
  dependencies {
    return [
      Dependency.new("std", "v1.0.0", "https://github.com/HackerOS-Linux-System/wren-std.git")
    ]
  }
}

Package.new().default()
```

Drugi argument `Dependency` to dowolny ref gita (tag, `HEAD`, sha) — to jedyne „przypięcie wersji”
w wren-package (nie ma lockfile). Nazwa (`"std"`) wyznacza katalog `wren_modules/std`.

## Układ repozytorium i `install.wren`

Moduły leżą w `src/`, a skrypty importują je jako `import "std/<moduł>"`. wren-console rozwiązuje
taki import do `wren_modules/std/<moduł>.wren` (płasko, bez `src/`), więc po samym `dirt install` pliki
nie są jeszcze tam, gdzie interpreter ich szuka. Zamyka to **`install.wren`** — bez zmiany struktury
repozytorium i bez zmiany importów w skryptach:

```sh
dirt install                                # klonuje std; launcher dirt uruchamia install.wren sam
wren wren_modules/std/install.wren          # to samo ręcznie (idempotentne, można powtarzać)
```

| polecenie | efekt |
|---|---|
| `wren install.wren` | (wewnątrz `wren_modules/<pakiet>/`) układa moduły z `src/` obok siebie |
| `wren install.wren --here` | to samo w klonie repozytorium (do testów; wygenerowane pliki są w `.gitignore`) |
| `wren install.wren --target DIR` | zapisuje do `DIR` (= katalog pakietu `std`) **tylko** moduły, `std.wren` i `LICENSE` — bez `.git`, `src/`, testów; np. `make install` |
| `wren install.wren --check` | tylko sprawdza układ i próbnie importuje wszystkie moduły |
| `wren install.wren --clean` | usuwa wygenerowane pliki (`src/` nietknięte) |

Po każdej instalacji skrypt sam importuje wszystkie moduły tym samym interpreterem; kod wyjścia 0 = OK.
Usuwa też moduły, których już nie ma w `src/` (lista w `.std-install`). Bez zależności — używa tylko
wbudowanych `io` i `os`, więc działa, zanim `std` jest użyteczne. Testy w repo (`wren test/run.wren`)
wymagają układu płaskiego: najpierw `wren install.wren --here`.

Pakiet `dirt` wykonuje `wren_modules/<pakiet>/install.wren` każdej zależności po `dirt install`
(konwencja „post-install”), więc w projektach zwykle nic nie trzeba robić ręcznie.

## Moduły

| import | klasa | co daje |
|---|---|---|
| `std/sys` | `Sys` | `call`/`run`/`output`/`exec`/`shell`, `getenv`/`setenv`/`unsetenv`, `spawn`/`poll`/`wait`/`kill`/`watch`, `mkdtemp`, `chmod`, `fileMode`, `isExecutable`, `isSocket`, `uid`, `selfExe`, `which`, `sleep`, `time`, `out`/`err`/`exit` |
| `std/shell` | `Shell` | `sh`/`shA`/`run`/`system`/`capture`, `quote` (dla `/bin/sh`), `q` (jak `%q` z Lua), `slice`/`trim`/`rtrim`/`lower`/`lines` (po bajtach), `read`/`write`, `die`/`err`, `readLine`/`prompt` |
| `std/fs` | `Fs` | `exists`/`isFile`/`isDir`, `read`/`tryRead`/`readLines`/`write`/`append`, `mkdirp`, `copy`/`move`/`remove`/`removeAll` (z zabezpieczeniem), `list`, `findUp`, `tempDir` |
| `std/path` | `Path` | `join`, `normalize`, `dirname`, `basename`, `ext`, `stem`, `resolve`, `isAbsolute` |
| `std/term` | `Term` | kolory (tylko na TTY, respektuje `NO_COLOR`), `info`/`warn`/`error`/`success`/`step`/`die` |
| `std/args` | `Args` | parser: flagi, opcje (`--x v`, `--x=v`), skróty (`-vo`), `--`, błędy po polsku |
| `std/semver` | `Semver` | `parse`, `compare`, `sort`, `latest`, `satisfies` (`^ ~ >= <= > < = \|\|`) |
| `std/git` | `Git` | `clone`/`checkout`/`fetch`/`head`/`resolve`, `lsRemote`/`tags`/`remoteSha` (bez pytań o hasło) |
| `std/net` | `Net` | `get`/`getJson`/`download` przez `curl` |
| `std/hpm` | `Hpm` | menedżer pakietów: `install`/`ensure`/`remove`/`update`/…, stan instalacji (`installed`, `currentVersion`, `satisfies`), indeks z obsługą katalogów (`index`, `source`, `manifest`, `latestVersion`) |
| `std/hk` | `Hk` | parser i serializator plików `.hk` (port `hk-parser` 4.0, wzorzec: crate Rust) |
| `std/hk_io` | `HkFile` | `parseFile`, zapis, `useProcessEnv()` dla `${env:X}` |
| `std/hackeros` | `HackerOS` | `lbBuild`, `forkyLink`, `setToken`, `moveBranding`, `buildTarget`, `hasBuilder` |
| `std/testing` | `Testing` | mini-framework testowy (`assertEq` głęboko porównuje listy/mapy) |
| `std` | `Std` | `Std.version`, `Std.modules` |

Wszystkie funkcje uruchamiające procesy przyjmują **argv jako listę** (bez powłoki), więc
spacje i cudzysłowy w argumentach nie są interpretowane. Wyjątki są nazwane wprost:
`Sys.shell`, `Shell.sh/run/system/capture` biorą gotowy tekst dla `/bin/sh` (cytuj przez `Shell.quote`).

## Migracja z `lib/hk.wren` (HackerOS)

`Hk.X` → `Shell.X` dla: `sh shA run system capture quote q slice trim rtrim lower lines basename
read write exists isdir env getenv err die readLine prompt exit`.
`Hk.X` → `HackerOS.X` dla: `lbBuild forkyLink setToken moveBranding buildTarget hasBuilder`.
Zachowanie jest takie samo (sprawdzone testami, m.in. `Shell.q` ≡ `string.format("%q")`).

## Migracja z `sys` (wren-hm)

`import "sys" for Sys` → `import "std/sys" for Sys`; API bez zmian. Dwa ograniczenia czystego
Wren (nie da się ich obejść bez kodu C), opisane też w nagłówku `sys.wren`:

* `Sys.exec` nie podmienia procesu — uruchamia program, czeka i kończy się jego kodem.
* Wren nie złapie SIGINT/SIGTERM wysłanego do samego runnera; `Sys.watch(pid)` zabija
  obserwowany proces przy `Sys.exit`, a dziecko startuje w tej samej grupie procesów, więc dostaje
  sygnał wysłany do całej grupy.

`Sys.getenv` czyta środowisko jednym wywołaniem `sh` na nazwę (wynik jest buforowany) —
`/proc/self/environ` jest nieużyteczne, bo wren-console czyta pliki według `stat().st_size` (=0 dla /proc).

## Testy

```sh
wren install.wren --here    # w klonie repozytorium: układa moduły z src/ (testy importują je względnie)
wren test/run.wren          # wszystkie *_test.wren
wren test/hk/run.wren       # testy parsera .hk (20 przypadków, przeniesione z hk-parser)
```

`test/hk/dump.wren` to dumper do testów różnicowych Rust ⇄ Wren (patrz `hk-parser/tests/parity`).

## Wersjonowanie

Tagi `vX.Y.Z` = wersje pakietu (`Std.version`, `package.wren`). W innych projektach przypinaj
tag: `Dependency.new("std", "v1.0.0", "…/wren-std.git")`.

## Licencja

MIT. Parser `.hk` pochodzi z `hk-parser` (MIT, HackerOS Team).
