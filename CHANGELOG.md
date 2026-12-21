# Changelog

## 1.0.0

Pierwsze wydanie biblioteki (wcześniej repozytorium zawierało tylko LICENSE).

### Dodane
- `std/sys`, `std/shell`, `std/fs`, `std/path`, `std/term`, `std/args`, `std/semver`, `std/git`,
  `std/net`, `std/hackeros`, `std/testing`, `std` (opis pakietu).
- `std/hk`, `std/hk_io` — port parsera `.hk` przeniesiony z `hk-parser` (katalog `wren/`, usunięty
  stamtąd), z jego testami (`test/hk`) i przykładem (`examples/hk_basic.wren`).
  `HkFile.useProcessEnv()` korzysta teraz z `Sys.getenv` (wersja z `/proc/self/environ` nie działała
  na wren-console).
- `package.wren` — opis pakietu dla Dirt (wren-package).

### Zastępuje
- `HackerOS/lib/hk.wren`, `HackerOS/tools/wren/` (łatany wren-cli),
  `Hacker-Mode/tools/wren-hm/` (natywny `sys`).
