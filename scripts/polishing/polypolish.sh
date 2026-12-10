#!/bin/bash
set -euo pipefail
# Positional arguments: assembly R1 R2 output_directory threads
assembly=$(realpath "$1")
r1=$(realpath "$2")
r2=$(realpath "$3")
out=$4
threads=$5
mkdir -p "$out"
tmp=$(mktemp -d "${SLURM_TMPDIR:-$PWD}/polypolish.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
exec 2> >(tee "$out/polypolish.stderr" >&2)
cp "$assembly" "$tmp/assembly.fasta"
bwa index "$tmp/assembly.fasta"
bwa mem -t "$threads" -a "$tmp/assembly.fasta" "$r1" > "$tmp/alignments_1.sam"
bwa mem -t "$threads" -a "$tmp/assembly.fasta" "$r2" > "$tmp/alignments_2.sam"
polypolish filter --in1 "$tmp/alignments_1.sam" --in2 "$tmp/alignments_2.sam" --out1 "$tmp/filtered_1.sam" --out2 "$tmp/filtered_2.sam"
rm "$tmp/alignments_1.sam" "$tmp/alignments_2.sam"
polypolish polish "$tmp/assembly.fasta" "$tmp/filtered_1.sam" "$tmp/filtered_2.sam" > "$out/polypolish.fasta"
test -s "$out/polypolish.fasta"
