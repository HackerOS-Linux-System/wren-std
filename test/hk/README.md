# Testy parsera `.hk` (std/hk)

* `run.wren` — 20 testów jednostkowych (przeniesione z hk-parser 4.0): `wren test/hk/run.wren`.
* `dump.wren` — dumper do testów różnicowych: czyta przypadki ze stdin (format z
  `hk-parser/tests/parity/gen.py`) i wypisuje kanoniczny zrzut; porównaj go bajt w bajt z
  wyjściem wyroczni Rusta (`hk-parser/tests/parity/oracle`), żeby sprawdzić zgodność z crate'em:

  ```sh
  python3 hk-parser/tests/parity/gen.py 1 100 1.0 0.0 > cases.txt
  wren test/hk/dump.wren < cases.txt > wren.out
  # oracle < cases.txt > rust.out   (cargo run w hk-parser/tests/parity/oracle)
  diff rust.out wren.out
  ```

Znane, zamierzone różnice (jak w hk-parser): Wren nie rozróżnia liczb całkowitych,
a `{}` / `[]` to prawdziwa mapa / lista.
