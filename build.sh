#!/data/data/com.termux/files/usr/bin/bash
# Pascak Script build — optimized (-O2)
set -e
fpc -B -O2 pascak_mainAPP.pas "$@"
