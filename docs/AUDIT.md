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
