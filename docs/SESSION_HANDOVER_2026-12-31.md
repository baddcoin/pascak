
# Session Handover — 2026-12-31 (Benchmark Session)

**Sesi sebelumnya:** Audit #1 (2026-12-29, 6 commits pushed)
**State:** 3 commit lokal ahead of origin (WIP, C33, benchmark fixes)
**Status:** Sistem terverifikasi; 6/6 new benchmarks PASS; C36 deferred

## Yang dikerjakan

Benchmark run untuk era post-replacement.

### Old benchmarks (vs v1.11.40 baseline)
- 5/7 within noise: VM arith, calls, array, string, JSON
- bench_dict.pas: FAIL -> PASS after C33 fix (3973 ms)
- Parser: methodology issue (--check rejects unit files)

### New benchmarks (6 dari WIP)
- 3/6 initially failed (param/environment issues)
- 3/6 passed first run (mod_branch, string_join, top_vs_func)
- All 6 PASS after 3-line fixes

## Commits (lokal, ahead of origin)

    5ef4141 fix(benchmarks): adjust 3 new benchmarks for Android limits
    810a759 fix(engine): restore dict string-key set/get (C33)
    705f482 wip: local cleanup + benchmark reorganization
    9428010 docs(audit): add session #1 audit report  [origin/main]

## Key finding: C33 (dict regression)

- opcSetIndex dtDict branch: entire SetValue block commented out
- Extra Push(GetValueClone) caused stack imbalance -> AV
- Regression from replacement era (backup v1.11.40 works)
- Fix: 4-line change (uncomment block + remove extra push)

## 3 benchmark fixes (5ef4141)

- bench_recursion: n=2000 -> n=1000 (was > MAX_CALL_STACK=1500)
- bench_ffi_calls: libm.so.6 -> /system/lib64/libm.so
  (Android no versioned .so; Bionic naming differs from glibc)
- bench_dict_num: N=20000 -> N=5000 (was > arrMax=10000 via keys.push)

## Open: C36 (VM bug, deferred)

- push() over arrMax=10000 -> AV (should be clean error)
- opcSetIndex has arrMax check (error 7), push() native does not
- Severity: MEDIUM. Defer to next session.

## Next session priorities

1. C36: fix arrMax check in push() native function
2. C23: verify TChunk.Constants GC safety via AddConstant
3. C26: out param misuse (3 locations)
4. C27: pointer-to-int in gui.pas:2587
5. Push pending commits to origin if not done

## Terminal tips
- Paste limit ~600-700 bytes; avoid backticks in heredoc
- Rebuild: fpc -B pascak_mainAPP.pas (~24s)
- .so fixtures: bash test/build_fixtures.sh
- Test suite: PASCAK_EXEC_POLICY=allow-all plus --dev

---

## Correction (2027-01-01): C36 was FALSE ALARM

- Original: "push() over arrMax=10000 -> AV"
- Reality: CLEAN FATAL ERROR (exit 1) with banner, source location, caret
- Cause of misdiagnosis: tail -5 truncated full error banner in Step 17
- Evidence: both a.push(i) method form and push(a,i) function form
  gave "=== PASCAL SCRIPT FATAL ERROR ===" + "Error: Index array out
  of bounds" + exit 1
- Both BuiltIn_Array_Push and Native_Push already have arrMax check
  (line 7337, error code 7)
- C36 CLOSED. No fix needed.

### C37 (new, LOW priority, cosmetic)

- Error message "Index array out of bounds" is misleading when
  triggered by push over arrMax (error code 7 shared with opcSetIndex)
- Fix would require new error code (e.g. 132) + message table entry
- Cosmetic only. Documented for future session if desired.
