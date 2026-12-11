#!/bin/bash
set -euo pipefail
assembly=$1; out=$2; threads=$3; isolate=$4; final=$5
mkdir -p "$(dirname "$out")"
dnaapler all -i "$assembly" -o "$out" -t "$threads" -p "$isolate" > "${out}.stdout" 2> "${out}.stderr"
test -s "$out/${isolate}_reoriented.fasta"
cp "$out/${isolate}_reoriented.fasta" "$final"
