#!/usr/bin/env python3
"""Archive task evidence from the current run's trace, never from published FASTAs."""
import csv
import hashlib
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

root, trace, repo = map(Path, sys.argv[1:])
run = json.loads((root / 'run.json').read_text())
params = run['parameters']

def write(name, header, rows):
    with (root / name).open('w', newline='') as f:
        w = csv.writer(f, delimiter='\t'); w.writerow(header); w.writerows(rows)

def git(*args):
    p = subprocess.run(['git', '-C', str(repo), *args], capture_output=True, text=True)
    return p.stdout.strip() if p.returncode == 0 else None

try:
    run['git_commit'] = git('rev-parse', 'HEAD')
    run['git_status'] = git('status', '--porcelain', '--untracked-files=normal')
except OSError:
    run['git_commit'] = run['git_status'] = None
# Record source contents by digest even when distributed as a ZIP.
files = [repo / 'main.nf', repo / 'nextflow.config', repo / 'VERSION']
for folder in ('modules', 'scripts', 'bin', 'envs', 'config'):
    files.extend(p for p in (repo / folder).rglob('*') if p.is_file())
write('source_sha256.tsv', ['file', 'sha256'], [(str(p.relative_to(repo)), hashlib.sha256(p.read_bytes()).hexdigest()) for p in sorted(files)])
(root / 'run.json').write_text(json.dumps(run, indent=2) + '\n')
if not trace.is_file():
    (root / 'WARNING.txt').write_text('Trace unavailable; task outcomes cannot be verified.\n')
    sys.exit('Trace unavailable')
shutil.copyfile(trace, root / 'trace.tsv')
with trace.open() as f:
    tasks = list(csv.DictReader(f, delimiter='\t'))
versions = set(); evidence = []; statuses = {}; prep_details = {}; environments = root / 'environments'; environments.mkdir(exist_ok=True)
for i, t in enumerate(tasks):
    name = t.get('name', ''); process = name.split(' (', 1)[0].split(':')[-1]
    tag = name.split(' (', 1)[1].removesuffix(')') if ' (' in name else ''
    status = t.get('status', 'UNKNOWN'); statuses.setdefault((process, tag), []).append(status)
    wd = Path(t.get('workdir') or '/nonexistent'); audit = wd / '.nano_audit'
    if process == 'PREP' and status in ('COMPLETED', 'CACHED'):
        qc = wd / tag / 'coverage.csv'
        if qc.is_file():
            with qc.open() as f: prep_details[tag] = next(csv.DictReader(f), {})
    dest = root / 'tasks' / f'{i:05d}_{re.sub(r"[^A-Za-z0-9._-]", "_", name)}'; dest.mkdir(parents=True, exist_ok=True)
    for source in (wd / '.command.sh', wd / '.command.err', audit / 'commands.log', audit / 'environment.txt'):
        if source.is_file(): shutil.copyfile(source, dest / source.name)
    packages = []
    if (audit / "packages.json").is_file():
        packages = json.loads((audit / "packages.json").read_text())
    if packages:
        raw = json.dumps(packages, sort_keys=True); digest = hashlib.sha256(raw.encode()).hexdigest()[:16]
        (environments / f'{digest}.json').write_text(raw)
        urls = [d.get('url') for d in packages]
        if all(urls): (environments / f'{digest}.explicit.txt').write_text('@EXPLICIT\n' + '\n'.join(urls) + '\n')
        for d in packages: versions.add((process, digest, d['name'], d['version'], d.get('build','')))
    else: digest = ''
    evidence.append((name, status, str(wd), str(dest.relative_to(root)), digest, 'yes' if (audit/'commands.log').is_file() else 'no'))
write('software_versions.tsv', ['process','environment_id','package','version','build'], sorted(versions))
write('task_evidence.tsv', ['task','status','workdir','archive','environment_id','command_trace_available'], evidence)

def outcome(process, isolate):
    states = statuses.get((process, isolate), [])
    if any(s in ('COMPLETED','CACHED') for s in states): return 'COMPLETED'
    if any(s in ('FAILED','ABORTED') for s in states): return 'FAILED' if 'FAILED' in states else 'ABORTED'
    return 'NOT_RECORDED'

def absolute(value):
    if not value or value.strip().upper() in ('NA','NONE'): return ''
    return str((Path(run['launch_dir']) / value.strip()).resolve())
rows = []
if (root/'input.csv').exists():
    with (root/'input.csv').open() as f:
        for r in csv.DictReader(f):
            isolate = r['Isolate'].strip(); lr = absolute(r.get('LongReads')); r1 = absolute(r.get('ShortReads1') or r.get('R1')); r2 = absolute(r.get('ShortReads2') or r.get('R2'))
            selected = (r.get('Assemble') or 'true').strip().lower() == 'true'
            prep = params['step'] == 'prep'; skip = not selected and not prep
            pol = ['NOT_APPLICABLE']*2 if prep else ['SKIPPED']*2 if skip or not (r1 or r2) else [outcome('POLYPOLISH',isolate),outcome('PYPOLCA',isolate)]
            finish = 'NOT_APPLICABLE' if prep else 'SKIPPED' if skip else outcome('FINALIZE_ASSEMBLY',isolate)
            assembly = 'NOT_APPLICABLE' if prep else 'SKIPPED' if skip else outcome('AUTOCYCLER_FINISH',isolate)
            out = Path(run['launch_dir']) / params['outdir']; final = str((out/'assembly'/isolate/f'{isolate}.fasta').resolve()) if finish=='COMPLETED' else ''
            trimmed = str((out/'prep'/isolate/'trimmed_reads'/f'{isolate}.trimmed.fastq.gz').resolve()) if prep and prep_details.get(isolate, {}).get('status') not in (None, 'READS_NOT_FOUND', 'TRIMMED_READS_EMPTY') else ''
            rows.append([isolate,lr,trimmed,r1,r2,prep_details.get(isolate, {}).get('genome_size', r.get('GenomeSize','')),prep_details.get(isolate, {}).get('min_read_depth') or r.get('MinReadDepth') or ('25' if not prep and selected else ''),str(selected).lower(),','.join(params['assemblers']) if not prep else '',prep_details.get(isolate, {}).get('status', outcome('PREP',isolate)) if prep else 'NOT_APPLICABLE',assembly,*pol,finish,final,run['version']])
write('isolate_provenance.tsv',['Isolate','LongReads','TrimmedLongReads','ShortReads1','ShortReads2','GenomeSize','MinReadDepth','Assemble','Assemblers','PrepStatus','AssemblyStatus','PolypolishStatus','PypolcaStatus','DNAaplerStatus','FinalAssembly','PipelineVersion'],rows)
