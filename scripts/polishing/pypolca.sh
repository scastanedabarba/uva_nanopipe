#!/bin/bash
set -euo pipefail
assembly=$1; r1=$2; r2=$3; out=$4; threads=$5; isolate=$6
mkdir -p "$(dirname "$out")"
pypolca run -a "$assembly" -1 "$r1" -2 "$r2" -t "$threads" -o "$out" -p "$isolate" --careful > "${out}.stdout" 2> "${out}.stderr"
test -s "$out/${isolate}_corrected.fasta"
