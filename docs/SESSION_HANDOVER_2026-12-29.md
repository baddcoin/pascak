# Session Handover — 2026-12-29

**Sesi sebelumnya:** Audit #1 (audit menyeluruh + 4 fix prioritas)
**State:** 4 fix + docs ter-commit lokal, belum di-push
**Status:** Sistem terverifikasi sehat, siap untuk pengembangan lanjutan

## Yang sudah dikerjakan

Audit penuh compiler stack Pascak Script, 4 fix prioritas:

| Commit | Concern | Deskripsi |
|---|---|---|
| cd54340 | C24 | Propagate source filename ke ExecuteString |
| fd5ac1b | C29 | Rekonstruksi FFI test fixtures + build script |
| e2749cf | C1 | Unifikasi TDataType (single source of truth) |
| 885cebe | C17 | Flush stdout/stderr sebelum libc__exit |

Lihat `docs/AUDIT.md` untuk laporan lengkap.

## Commit (lokal, belum di-push)

    885cebe (HEAD) fix(engine): flush stdout/stderr before libc__exit (C17)
    e2749cf        refactor(types): unify TDataType (C1)
    fd5ac1b        test(ffi): reconstruct FFI test fixtures (C29)
    cd54340        fix(engine): propagate source filename (C24)
    ee22598        Update PASCAK source code  [origin/main]

## Untuk sesi berikutnya

Sebelum mulai:

    cd ~/projects/pascak
    git status --short
    git log -5 --oneline

Jika rebuild: fpc -B pascak_mainAPP.pas (~24s)
Jika .so hilang: bash test/build_fixtures.sh

Saran aksi:

1. Push 4 fix + docs sesi ini ke origin
2. Lanjut ke concern terbuka:
   - C26: out param misuse (3 lokasi)
   - C27: pointer-to-int di gui.pas
   - C23: verifikasi TChunk.Constants GC
3. Atau lanjut ke pengembangan fitur

## Environment reminders

- Working dir: ~/projects/pascak (mirror ~/storage/downloads/termux/pascak)
- Build: fpc -B pascak_mainAPP.pas (~24s, 0 errors, 24 warnings)
- Test full suite:
    PASCAK_BIN=$PWD/pascak_mainAPP PASCAK_TESTDIR=$PWD/test \
    PASCAK_EXEC_POLICY=allow-all \
    ./pascak_mainAPP --dev test/test_all.pas
  Expected: 30 PASS / 0 FAIL / 1 SKIP
- Test fixtures: bash test/build_fixtures.sh
- Env toggles: PASCAK_VM_FAST_STACK=1, PASCAK_FULL_CLEANUP=1,
  PASCAK_EXEC_POLICY=allow-all (hanya dengan --dev)

## Key files reference

- pascak_engine.pas — compiler + VM core (22.272 baris)
- pascak_gui.pas — GUI toolkit (7.510 baris)
- pascak_lexer.pas — lexer (464 baris)
- pascak_token.pas — 77 token types
- pascak_vm_instruction_types.pas — 84 opcodes
- docs/AUDIT.md — laporan audit lengkap
- test/build_fixtures.sh — FFI test fixture build script
- test/test_ffi_lib.c — FFI test source (23 fungsi)

## Terminal tips

- Set export GIT_PAGER=cat untuk hindari pager
- /tmp tidak ada di Termux — pakai $HOME atau relative path
- Paste limit ~700 byte/chunk — chunk kecil, hindari backticks
- Shared storage ~/storage/downloads noexec — binary harus di $HOME
- gcc + clang tersedia di /data/data/com.termux/files/usr/bin/
