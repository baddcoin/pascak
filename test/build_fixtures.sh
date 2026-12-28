#!/data/data/com.termux/files/usr/bin/bash
# Build test fixture libraries (.so) for Pascak FFI tests.
# Run from repo root: bash test/build_fixtures.sh
set -e

cd "$(dirname "$0")"

echo "[build_fixtures] Compiling libpascak_test.so (from test_lib.c)..."
gcc -shared -fPIC -o ../libpascak_test.so test_lib.c
echo "  -> ../libpascak_test.so ($(stat -c%s ../libpascak_test.so) bytes)"

echo "[build_fixtures] Compiling libpascak_ffi_test.so (from test_ffi_lib.c)..."
gcc -shared -fPIC -o ../libpascak_ffi_test.so test_ffi_lib.c
echo "  -> ../libpascak_ffi_test.so ($(stat -c%s ../libpascak_ffi_test.so) bytes)"

echo "[build_fixtures] Done."
