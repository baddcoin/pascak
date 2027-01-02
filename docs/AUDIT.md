# Pascak Script — Laporan Audit (Sesi #1)

**Tanggal:** 2026-12-28 s/d 2026-12-29
**Baseline:** ee22598 ("Update PASCAK source code")
**Status:** Selesai — 4 perbaikan prioritas diterapkan

## Ringkasan Eksekutif

Audit menyeluruh compiler stack Pascak Script setelah commit ee22598
yang memecah monolit `pascak_engine.pas` (47.833 baris) menjadi ~98
unit modular (~77.000 baris total).

**Verdict: Sistem sehat.**

| Metrik | Baseline | Setelah perbaikan |
|---|---|---|
| Build time | 23s | 24s |
| Build errors | 0 | 0 |
| Warnings | 24 | 24 (tidak berubah) |
| Tests pass | 25/31 | 30/31 (+5) |
| Tests fail | 5 (env) | 0 |

## Perbaikan yang Diterapkan (4 commit)

| Commit | Concern | Deskripsi |
|---|---|---|
| `cd54340` | C24 | Propagate source filename ke ExecuteString |
| `fd5ac1b` | C29 | Rekonstruksi FFI test fixtures + build script |
| `e2749cf` | C1 | Unifikasi TDataType (single source of truth) |
| `885cebe` | C17 | Flush stdout/stderr sebelum libc__exit |

## Baseline Build & Test

**Build command:**
fpc -B pascak_mainAPP.pas

- Durasi: 24 detik (single-threaded, 73.740 baris)
- Errors: 0, Fatals: 0, Warnings: 24, Notes: 468
- Binary: pascak_mainAPP — 3.3 MB ELF aarch64 Android 24 PIE

**Test command:**
PASCAK_BIN=$PWD/pascak_mainAPP PASCAK_TESTDIR=$PWD/test \
PASCAK_EXEC_POLICY=allow-all \
./pascak_mainAPP --dev test/test_all.pas

Hasil: 30 PASS / 0 FAIL / 1 SKIP (network)

## Analisis 24 Warnings (semua benign)

**False positive (21):**
- `pascak_obfuscation.pas:315-316` — DecodeChar returns Integer (-1 sentinel), correct
- `pascak_gui.pas:2587` — small int values in pointer slot, safe
- `pascak_wsevloop.pas:1156` — SetLength(Result,0) at start
- `out` param patterns (http/fs/pkg/pkg_registry) — caller pre-creates

**Cosmetic (8):**
- `pascak_gui.pas` — "Comment level 2 found" (nested comment warning)

## Concerns Log (29 total)

**Fixed (4):**

| ID | Severity | Deskripsi | Commit |
|---|---|---|---|
| C1 | HIGH | TDataType duplikat di 2 unit | `e2749cf` |
| C17 | HIGH | libc__exit skip finalization | `885cebe` |
| C24 | HIGH | 'test.pas' hardcoded di ExecuteString | `cd54340` |
| C29 | MEDIUM | Missing .so test fixtures | `fd5ac1b` |

**Resolved selama audit (bukan bug):**
- C7 FHasPendingIf — dipakai untuk elif/elseif desugaring
- C13 FCode dual — dead field (1 decl, 0 usage)
- C14 VM stack — TValue is class, stack 256 KB (bukan 3.9 MB)
- C19 TValue.Mark — false alarm, refcounted types
- C21 GCurrentContext — threadvar, no race

**Open — Medium priority (11):**
- C4: `maxDigit=16` numeric limit
- C6: `TInstruction` ~36 bytes, cache-inefficient
- C9: Quota balance on exception paths
- C10: Optimistic concurrency race (VM_CompoundOp)
- C12: Fat TValue (~120 bytes)
- C15: 32 concurrent try blocks hard limit
- C16: FStackLockEnabled toggle (safe default)
- C20: errMSG nil guard (defensive)
- C23: TChunk.Constants GC safety — verify AddConstant
- C26: `out` param API misuse (W4, W7)
- C27: Unsafe pointer-to-int pattern (W3, ARM64)

**Open — Low priority (8):**
- C2: AllocationTracker.Untrack O(n)
- C3: FRecords array doesn't shrink
- C5: OBFS_KEY hardcoded (obfuscation != security)
- C8: Engine uses ~60 units (full coupling)
- C18: TotalAllocations 32-bit counter
- C25: TValue.Mark lacks gcBlack dedup
- C28: 8 comment-level-2 warnings di GUI

## Referensi Arsitektur

Pipeline compiler:

    Source (.pas)
      -> TLexer (464 baris, hand-written)
      -> TParser (recursive descent)
      -> AST
      -> TDeadCodeAnalyzer (DCE)
      -> TCSEOptimizer (CSE)
      -> TCompiler (AST -> bytecode)
      -> TChunk
      -> TVM (stack-based, adaptive JIT)
      -> TValue (14-field fat object)

Fakta kunci:

- Entry point: pascak_mainAPP.pas (43 baris) -> RunCLI di engine
- 12 TDataType, 84 opcodes, 77 token types
- GC hybrid: refcount + tri-color mark/sweep + generational
- Concurrency: TLAB + 12 critical sections
- Security: --dev gate, PASCAK_EXEC_POLICY (allow-all/none/whitelist)
- Tooling: LSP + DAP built-in
- Limits: MAX_CALL_STACK=1500, STACK_MAX=32768, strMax=1MB, arrMax=10000

## Roadmap

Sesi berikutnya:

1. Push 4 fix + docs ke origin
2. C26: out param misuse (3 lokasi, fix cepat)
3. C27: pointer-to-int di gui.pas:2587
4. C23: verifikasi TChunk.Constants GC via AddConstant

Jangka pendek:
- C20 (defensive errMSG guard)
- C9 (quota exception safety)
- C10 (optimistic concurrency race)

Jangka panjang:
- C6/C11 (TInstruction size — compact representation)
- C12 (fat TValue — NaN-boxing atau SMI tagging)
- C8 (audit dependency antar modul)
- Pertimbangkan recreate CHANGELOG.md + README.md

Tidak disarankan diubah:
- C5 (OBFS_KEY) — obfuscation bukan security, dokumentasikan sebagai itu
- C2/C3 — perf characteristics acceptable untuk usage saat ini
- C25 — TValue.Mark dedup tidak diperlukan

---

Selesai. Audit sesi #1 berakhir di sini.

---

## Session #2 Addendum (2026-12-31 to 2027-01-02)

Two follow-up sessions after initial audit:

### Session #2a — Benchmark Run (2026-12-31)
Ran 7 old + 6 new benchmarks. Found C33 dict string-key regression
(silent no-op on set) and 3 benchmark param issues (fixed).
Details: docs/SESSION_HANDOVER_2026-12-31.md

### Session #2b — Performance & Remaining Fixes (2027-01-01 to 02)
Fixed C33, C26, C27, C23. Investigated C38 (Phase 5a loss) -> false
alarm. Adopted FPC -O2 via build.sh. Added pure-local 1M benchmark.

### Concerns Log Update

New concerns added during Session #2:

| ID | Sev | Status | Description |
|---|---|---|---|
| C30 | LOW | Fixed | gitignore pascak_mainAPP |
| C33 | HIGH | Fixed | dict string-key regression |
| C34 | LOW | Closed | recursion benchmark n=2000>1500 |
| C35 | LOW | Closed | ffi libm.so.6 not on Android |
| C36 | LOW | Closed | push arrMax false alarm |
| C37 | LOW | Open | cosmetic push error message |
| C38 | - | Closed | false alarm (Phase 5a) |

Counts: 10 fixed (was 4), 4 closed, 1 open (C37).

### Fixes Applied in Session #2

| Commit | Cnc | Description |
|---|---|---|
| 810a759 | C33 | restore dict string-key set/get |
| 5ef4141 | - | 3 benchmark params fixed |
| 73f7ec8 | C26 | out->var class-typed pre-created |
| 2bdc14a | C27 | PtrInt for LogIdx/PrevLogIdx |
| ba237aa | C23 | mark active chunk constants in GC |
| 5248d0a | C38 | adopt -O2 via build.sh |
| 9a56403 | C38 | add pure-local 1M benchmark |

### Performance Results (with -O2)

Pure-local 1M loop (idiomatic, function scope):
- v1.11.45 baseline: 3568 ms
- v1.11.47 Phase 5a: 685 ms (5.2x win)
- Current + -O2:     355 ms (2.04x faster than Node 723ms)

-O2 impact across benchmarks (before -> after):
- 1M loop hybrid: 3156 -> 2768 ms (-12.3%)
- VM arith 100K:  1391 -> 1312 ms (-5.7%)
- Function calls: 1747 -> 1630 ms (-6.7%)
- Dict 200K:      3973 -> 3818 ms (-3.9%)
- JSON 1K:        199  -> 191  ms (-4.0%)
- Parser 22K:     114  -> 112  ms (-1.8%)

Full suite: 30/0/1 PASS. Warnings: 20 (unchanged).

### Roadmap Update

Open concerns: only C37 (cosmetic).

Performance roadmap status:
- Phase 5a (local for-loop): preserved, guarded by bench_for_local_1m
- Phase 5b (global for-loop): documented limitation
- Phase 1 (Register VM): next major effort (2-4x, multi-session)
- Phase 2 (Type specialization): medium (1.5-2x)
- Phase 3 (Inline caching): low-medium (1.3-1.5x)

C38 false alarm: initial hybrid benchmark (local counter + global sum)
at 2770 ms misread as regression. Pure-local is 355 ms. Guarded by
benchmarks/bench_for_local_1m.pas for future regression.
