import json
import os
import pathlib
import subprocess
import xml.etree.ElementTree as ET
ROOT=pathlib.Path(__file__).resolve().parents[1]
def encode(function,value):
    script='source "$1/lib/core.sh"; '+function+' "$2"'
    return subprocess.run(['bash','-c',script,'_',str(ROOT),value],capture_output=True,check=True).stdout
for text in ('plain','quotes " slash \\ newline\n\x1b','हिन्दी · café · 🔐','[link](https://example.invalid) <script> & text'):
    encoded=encode('json_string',text)
    assert encoded.isascii() and json.loads(encoded)==text,(text,encoded)
    xml=encode('xml_string',text)
    element=ET.fromstring(b'<root>'+xml+b'</root>')
    expected=text.replace('\n','?').replace('\x1b','?')
    assert element.text==expected,(text,xml)
# Linux path bytes do not have to be valid UTF-8. Reports remain valid data.
odd=os.fsdecode(b'filename-\xff-\xfe')
assert isinstance(json.loads(encode('json_string',odd)),str)
ET.fromstring(b'<root>'+encode('xml_string',odd)+b'</root>')
md=encode('markdown_string','[click](https://example.invalid) ![image](x) *strong*').decode()
assert '\\[click\\]' in md and '\\!\\[image\\]' in md
print('PASS: Unicode/emoji round trips, invalid UTF-8 bytes, XML controls and Markdown link escaping')
