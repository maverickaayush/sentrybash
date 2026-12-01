import pathlib
import subprocess
import tempfile
import os
ROOT = pathlib.Path(__file__).resolve().parents[1]

def probe(body, root='/'):
    script='set -Eeuo pipefail; source "$1/lib/core.sh"; source "$1/lib/probes.sh"; SB_ROOT=$2; probe_exec() { "$@"; }; '+body+'; printf "%s\\n%s" "$status" "$observed"'
    r=subprocess.run(['bash','-c',script,'_',str(ROOT),str(root)],capture_output=True,text=True)
    assert r.returncode==0,(r.returncode,r.stdout,r.stderr,body)
    return r.stdout.split('\n',1)

# Effective SSH settings: fake command output, not a second config parser.
for key,wanted in [('permitrootlogin','no'),('permitemptypasswords','no'),('passwordauthentication','no')]:
    assert probe(f'sshd() {{ echo "{key} no"; }}; ssh_setting {key} no')[0]=='PASS'
    assert probe(f'sshd() {{ echo "{key} yes"; }}; ssh_setting {key} no')[0]=='FAIL'
    assert probe(f'sshd() {{ return 1; }}; ssh_setting {key} no')[0]=='UNKNOWN'
for value,expected in [('4','PASS'),('0','FAIL'),('8','FAIL'),('unknown','FAIL')]:
    assert probe(f'sshd() {{ echo "maxauthtries {value}"; }}; ssh_setting maxauthtries 4 maximum')[0]==expected
for active,expected in [('active','FAIL'),('inactive','PASS')]:
    assert probe(f'systemctl() {{ printf "LoadState=loaded\\nActiveState={active}\\nUnitFileState=disabled\\n"; }}; service_absent telnet.socket')[0]==expected
assert probe('systemctl() { return 1; }; service_absent telnet.socket')[0]=='UNKNOWN'
for prop,kind in [('NTP','enabled'),('NTPSynchronized','sync')]:
    for val,expected in [('yes','PASS'),('no','FAIL'),('','UNKNOWN')]:
        assert probe(f'timedatectl() {{ echo "{val}"; }}; time_probe {kind}')[0]==expected
assert probe('nft() { printf "table inet filter {\\n chain input {\\n  type filter hook input priority 0; policy drop;\\n }\\n}"; }; firewall_probe active')[0]=='PASS'
assert probe('nft() { echo ""; }; firewall_probe active')[0]=='UNKNOWN'
assert probe('nft() { return 1; }; firewall_probe active')[0]=='UNKNOWN'
with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp)
    def put(path,text):
        dest=root/path.lstrip('/');dest.parent.mkdir(parents=True,exist_ok=True);dest.write_text(text);return dest
    put('/etc/passwd','root:x:0:0:root:/root:/bin/bash\nuser:x:1000:1000::/home/user:/bin/bash\n')
    assert probe('account_check uid0',root)[0]=='PASS'
    put('/etc/passwd','root:x:0:0::/:/bin/bash\nextra:x:0:0::/:/bin/bash\n')
    assert probe('account_check uid0',root)[0]=='FAIL'
    assert probe('account_check duplicate_uid',root)[0]=='FAIL'
    put('/etc/shadow','root:!::0:99999:7:::\nuser:$hash:1:0:90:7:::\n')
    assert probe('account_check empty_hash',root)[0]=='PASS'
    assert probe('account_check ageing',root)[0]=='PASS'
    put('/etc/shadow','user::1:0:99999:7:::\n')
    assert probe('account_check empty_hash',root)[0]=='FAIL'
    assert probe('account_check ageing',root)[0]=='FAIL'
    setting=put('/proc/sys/kernel/randomize_va_space','2\n')
    assert probe('read_setting /proc/sys/kernel/randomize_va_space 2',root)[0]=='PASS'
    setting.write_text('0\n')
    assert probe('read_setting /proc/sys/kernel/randomize_va_space 2',root)[0]=='FAIL'
    setting.unlink()
    assert probe('read_setting /proc/sys/kernel/randomize_va_space 2',root)[0]=='UNKNOWN'
    (root/'etc/passwd').unlink();(root/'etc/passwd').symlink_to('/etc/passwd')
    assert probe('account_check uid0',root)[0]=='UNKNOWN'
    assert probe('ssh_setting permitrootlogin no',root)[0]=='UNKNOWN'
    assert probe('service_absent telnet.socket',root)[0]=='UNKNOWN'
    assert probe('firewall_probe active',root)[0]=='UNKNOWN'
    assert probe('time_probe sync',root)[0]=='UNKNOWN'
print('PASS: SSH/service/firewall/time live probes, account/kernel fixtures, offline isolation, escaped symlinks')
with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp);(root/'etc').mkdir()
    for name,kind in [('passwd','uid0'),('shadow','empty_hash')]:
        (root/'etc'/name).write_text('')
        assert probe(f'account_check {kind}',root)[0]=='UNKNOWN'
        (root/'etc'/name).write_text('malformed:line\n')
        assert probe(f'account_check {kind}',root)[0]=='UNKNOWN'

assert probe('systemctl() { return 0; }; service_absent telnet.socket')[0]=='UNKNOWN'
assert probe('sshd() { echo "maxauthtries 08"; }; ssh_setting maxauthtries 4 maximum')[0]=='FAIL'
assert probe("nft() { echo 'comment hook input'; }; firewall_probe active")[0]=='UNKNOWN'
with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp);(root/'etc').mkdir()
    passwd=root/'etc/passwd'
    passwd.write_text('root:x:0:0::/:/bin/bash\nextra:x:00:0::/:/bin/bash\n')
    assert probe('account_check uid0',root)[0]=='FAIL'
    assert probe('account_check duplicate_uid',root)[0]=='FAIL'
    passwd.write_text('root:x:0:0::/:/bin/bash\nextra:x:99999999999999999999:0::/:/bin/bash\n')
    assert probe('account_check uid0',root)[0]=='UNKNOWN'
# Group policy probes use stubbed metadata; fixture owners stay unchanged.
script='''source "$1/lib/core.sh"
check_file_policy() { status=PASS; observed='uid=0 mode=640'; TARGET=/fixture/shadow; }
target_file() { TARGET=$2; }
stat() { echo 1234; }
'''
with tempfile.TemporaryDirectory() as temp:
    group=pathlib.Path(temp)/'group';group.write_text('root:x:0:\nshadow:x:42:\n')
    # Source helper receives its own target_file argument, so bind the fixture path explicitly.
    body=script.replace('target_file() { TARGET=$2; }','target_file() { TARGET=$GROUP_FIXTURE; }')
    body+='\nGROUP_FIXTURE=$2; secret_file_policy /etc/shadow 640; printf "%s" "$status"\n'
    r=subprocess.run(['bash','-c',body,'_',str(ROOT),str(group)],capture_output=True,text=True,check=True)
    assert r.stdout=='FAIL'
    group.write_text('root:x:0:\nshadow:x:1234:\n')
    r=subprocess.run(['bash','-c',body,'_',str(ROOT),str(group)],capture_output=True,text=True,check=True)
    assert r.stdout=='PASS'
print('PASS: numeric UID aliases/limits and shadow-file group policy')

for sample, expected in [('rw,nodev,nosuid','PASS'), ('ro,nosuid','FAIL'),
                         ('rw,nodevice','FAIL'), ('bogus','UNKNOWN'),
                         ('rw,nodev\nro','UNKNOWN'), ('','UNKNOWN')]:
    import shlex
    body = f"findmnt() {{ printf '%s' {shlex.quote(sample)}; }}; mount_option /tmp nodev"
    assert probe(body)[0] == expected
with tempfile.TemporaryDirectory() as temp:
    assert probe('findmnt() { exit 98; }; mount_option /tmp nodev',temp)[0] == 'UNKNOWN'
print('PASS: active mount flags, exact token matching, unavailable evidence and offline roots')
assert probe('ufw() { printf "Status: active\nDefault: deny (incoming), allow (outgoing)\n"; }; firewall_probe active')[0]=='PASS'
assert probe('ufw() { printf "Status: active\nDefault: deny (incoming), allow (outgoing)\n"; }; firewall_probe policy')[0]=='PASS'
assert probe('iptables() { echo "-P INPUT DROP"; }; firewall_probe active')[0]=='PASS'
with tempfile.TemporaryDirectory() as temp:
    log=pathlib.Path(temp)/'var/log/auth.log';log.parent.mkdir(parents=True);log.write_text('fixture')
    assert probe('lsattr() { echo "-----a--------- /fixture"; }; log_probe append',temp)[0]=='PASS'
    assert probe('lsattr() { echo "--------------- /fixture"; }; log_probe append',temp)[0]=='FAIL'
    assert probe('lsattr() { return 1; }; log_probe append',temp)[0]=='UNKNOWN'
print('PASS: append-only log attribute evidence and unavailable attributes')
