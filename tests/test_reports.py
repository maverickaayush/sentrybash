import json
import pathlib
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from html.parser import HTMLParser

ROOT = pathlib.Path(__file__).resolve().parents[1]

def run(root, *args):
    return subprocess.run(['bash', str(root/'sentrybash.sh'), *args], capture_output=True, text=True)

with tempfile.TemporaryDirectory() as temp:
    root = pathlib.Path(temp)/'installation'
    root.mkdir()
    shutil.copy(ROOT/'sentrybash.sh', root)
    for name in ('lib','report','profiles','monitor'):
        shutil.copytree(ROOT/name, root/name)
    checks = root/'checks.d'/'accounts'
    checks.mkdir(parents=True)
    for i, status in enumerate(('pass','fail','unknown'), 1):
        (checks/f'SB-TEST-{i:03}.sh').write_text(f'''id=SB-TEST-{i:03}
title='<script>alert("x")</script> & "quotes"'
category=accounts
severity=high
expected='<expected>'
why=reason
remediation='</dd><img src=x onerror=alert(1)>'
breaks=none
audit() {{ {status} '<observed & text>'; }}
''')
    data=json.loads(run(root,'audit','--json').stdout)
    assert data['coverage']=={'observed':2,'applicable':3,'percent':66}
    assert '2 of 3 applicable checks (66%)' in run(root,'audit','--brief').stdout
    assert data['categories']['accounts']['score']==33
    assert data['score']==33
    metrics = run(root,'audit','--prometheus','-')
    assert metrics.returncode == 2
    assert 'sentrybash_audit_score{profile="server"} 33' in metrics.stdout
    assert 'sentrybash_category_score{profile="server",category="accounts"} 33' in metrics.stdout
    for label,value in [('PASS',1),('FAIL',1),('UNKNOWN',1),('WAIVED',0)]:
        assert f'sentrybash_audit_checks{{profile="server",status="{label}"}} {value}' in metrics.stdout
    assert '<observed' not in metrics.stdout and str(root) not in metrics.stdout
    prom_file = pathlib.Path(temp)/'audit.prom'
    assert run(root,'audit','--prometheus',prom_file).returncode==2
    assert prom_file.read_text()==metrics.stdout
    r=run(root,'audit','--junit')
    assert r.returncode==2
    xml=ET.fromstring(r.stdout)
    assert xml.attrib['failures']=='1' and xml.attrib['skipped']=='1'
    assert len(xml.findall('testcase'))==3
    r=run(root,'audit','--html','-')
    assert r.returncode==2 and '&lt;script&gt;' in r.stdout
    class Tags(HTMLParser):
        def __init__(self): super().__init__(); self.tags=[]
        def handle_starttag(self,tag,attrs): self.tags.append(tag)
    parser=Tags();parser.feed(r.stdout)
    assert '<legend>Show findings</legend>' in r.stdout
    for status in ('PASS','FAIL','UNKNOWN'):
        assert f'id="show-{status}">{status} (1)' in r.stdout
    assert 'id="show-WAIVED" disabled>WAIVED (0)' in r.stdout
    assert 'script' not in parser.tags and 'img' not in parser.tags
    out=pathlib.Path(temp)/'report with spaces.html'
    assert run(root,'audit','--html',str(out)).returncode==2
    assert out.read_text()==r.stdout
    original=pathlib.Path(temp)/'original';original.write_text('preserve')
    symlink=pathlib.Path(temp)/'link';symlink.symlink_to(original)
    assert run(root,'audit','--html',str(symlink)).returncode==2
    assert original.read_text()=='preserve'
    assert run(root,'audit','--json','--junit').returncode==2
    assert run(root,'audit','--markdown').stdout.startswith('# SentryBash audit')

print('PASS: JSON/JUnit/HTML/Markdown, report injection escaping, atomic report and symlink refusal')
