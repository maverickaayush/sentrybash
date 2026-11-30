#!/usr/bin/env python3
"""Build a deterministic, standalone Bash artifact from trusted source files."""
import hashlib
import pathlib
import re
import shlex
import sys

ROOT=pathlib.Path(__file__).resolve().parents[1]
OUT=pathlib.Path(sys.argv[1]).resolve() if len(sys.argv)>1 else ROOT/'dist'
entry=(ROOT/'sentrybash.sh').read_text()
checks=sorted((ROOT/'checks.d').glob('*/*.sh'))
cases=[]
ids=[]
for path in checks:
    match=re.search(r'^id=([A-Z0-9-]+)$',path.read_text(),re.M)
    if not match: raise SystemExit(f'Invalid check ID: {path}')
    check_id=match[1]
    if check_id in ids: raise SystemExit(f'Duplicate ID: {check_id}')
    ids.append(check_id)
    cases.append(f'{check_id})\n{path.read_text()}\n;;')
loader='case $1 in\n'+'\n'.join(cases)+'\n*) die "Unknown bundled check: $1" ;;\nesac'
profile_cases='case $profile in\n'+'\n'.join(f'{p.stem}) printf "%s\\n" {shlex.quote(p.read_text())} ;;' for p in sorted((ROOT/'profiles').glob('*.conf')))+'\nesac'
pieces=[]
for line in entry.splitlines(keepends=True):
    if line.startswith('# shellcheck source='): continue
    match=re.match(r'^source "\$BASE_DIR/([^"]+)"$',line.rstrip())
    if not match:
        pieces.append(line);continue
    module=match[1]
    body=(ROOT/module).read_text()
    if module=='lib/core.sh':
        body=body.replace('    source "$1"','    '+loader)
        body=re.sub(r'^check_files\(\).*$', 'check_files() { printf \'%s\\\\n\' '+ ' '.join(shlex.quote(i) for i in ids)+'; }',body,flags=re.M)
    if module=='lib/audit.sh':
        body=body.replace('done < "$BASE_DIR/profiles/$profile.conf"',f'done <<< "$({profile_cases})"')
    pieces.append(f'\n# Begin {module}\n{body}\n# End {module}\n')
output=''.join(pieces)
if re.search(r'^source ',output,re.M): raise SystemExit('Unresolved runtime module dependency')
OUT.mkdir(parents=True,exist_ok=True)
path=OUT/'sentrybash';path.write_text(output);path.chmod(0o755)
digest=hashlib.sha256(path.read_bytes()).hexdigest()
(OUT/'SHA256SUMS').write_text(f'{digest}  sentrybash\n')
print(path)
