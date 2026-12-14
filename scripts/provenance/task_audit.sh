# Sourced by each Nextflow task. Keep trace separate from scientific stdout/stderr.
mkdir -p .nano_audit
printf '%s\n' "${CONDA_PREFIX:-}" > .nano_audit/environment.txt
if [[ -n ${CONDA_PREFIX:-} && -d $CONDA_PREFIX/conda-meta ]]; then
    python3 -c 'import glob,json,sys; print(json.dumps([{k:v for k,v in json.load(open(p)).items() if k in ("name","version","build","url","sha256","md5","channel","subdir")} for p in sorted(glob.glob(sys.argv[1]+"/conda-meta/*.json"))]))' "$CONDA_PREFIX" > .nano_audit/packages.json
fi
export NANO_AUDIT_LOG="$PWD/.nano_audit/commands.log"
export BASH_ENV="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/trace_shell.sh"
source "$BASH_ENV"
