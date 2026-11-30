import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as temp:
    base=pathlib.Path(temp);root=base/'host';root.mkdir(mode=0o700)
    target=root/'config';target.write_text('original');target.chmod(0o600)
    for phase in ('staged','target-temp','target-dir'):
        state=base/('state-'+phase)
        script='''set -Eeuo pipefail; umask 077
source "$1/lib/core.sh"; source "$1/lib/state.sh"; source "$1/lib/transaction.sh"
SB_ROOT=$2; SB_STATE=$3; FAULT=$4; FAILED=no
sync() {
    if [[ $FAILED == no ]]; then
        case $FAULT in
            staged) if [[ "$*" == *'/staged'* ]]; then FAILED=yes; return 1; fi ;;
            target-temp) if [[ "$*" == *'.sentrybash.'* ]]; then FAILED=yes; return 1; fi ;;
            target-dir) if [[ $# == 2 && $1 == -- && $2 == "$SB_ROOT" ]]; then FAILED=yes; return 1; fi ;;
        esac
    fi
    command sync "$@"
}
transaction_begin
transaction_apply_file "$2/config" changed 1
transaction_commit
'''
        r=subprocess.run(['bash','-c',script,'_',str(ROOT),str(root),str(state),phase],capture_output=True,text=True)
        assert r.returncode==2,(phase,r.stdout,r.stderr)
        assert target.read_text()=='original',(phase,r.stdout,r.stderr)
        tx=(state/'last').read_text().strip()
        assert (state/'transactions'/tx/'state').read_text().strip()=='reverted',(phase,r.stderr)
print('PASS: injected backup/staging, target-file and target-directory flush failures preserve or restore originals')
