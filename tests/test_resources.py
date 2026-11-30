import pathlib
import subprocess
ROOT=pathlib.Path(__file__).resolve().parents[1]
def collect(disk,inodes):
    script='''set -Eeuo pipefail
source "$1/lib/core.sh"; source "$1/monitor/watch.sh"
probe_exec() { "$@"; }
df() {
    printf 'Filesystem Blocks Used Available Use%% Mounted\\n'
    if [[ $1 == -Pi ]]; then printf 'root 100 1 99 %s /\\n' "$3"; else printf 'root 100 1 99 %s /\\n' "$2"; fi
}
'''
    # Use separate test variables because df positional arguments belong to df.
    script=script.replace('"$3"','"$TEST_INODES"').replace('"$2"','"$TEST_DISK"')
    script+='\nTEST_DISK=$2; TEST_INODES=$3; resource_collect\n'
    return subprocess.run(['bash','-c',script,'_',str(ROOT),disk,inodes],capture_output=True,text=True)
for disk,inodes in [('20%','10%'),('89%','89%')]:
    r=collect(disk,inodes);assert r.returncode==0 and not r.stdout,(r.stdout,r.stderr)
r=collect('90%','95%');assert r.returncode==0 and r.stdout.count('HIGH')==2
for disk,inodes in [('unknown','10%'),('101%','10%'),('10%','-')]:
    r=collect(disk,inodes);assert r.returncode==2,(r.stdout,r.stderr)
print('PASS: disk/inode threshold boundaries and unavailable/malformed resource evidence')
