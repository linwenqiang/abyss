"""离线检查归档与原生画板的衔接。不打开窗口、不修改画布。"""
from html.parser import HTMLParser
from pathlib import Path
from unittest.mock import patch
from urllib.parse import unquote
import json
import sys
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'work/project-home'))
import board
from PIL import Image


class Archive(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = []
        self.paths = []

    def handle_starttag(self, tag, attrs):
        data = dict(attrs)
        if tag == 'article':
            self.ids.append(data['id'])
        for attr in ('src', 'href'):
            if attr in data:
                path = (ROOT / unquote(data[attr])).resolve()
                assert path.is_relative_to(ROOT) and path.is_file(), path
                self.paths.append(path)


page = ROOT / '成果库.html'
rows = json.loads((ROOT / '管理/成果.json').read_text(encoding='utf-8-sig'))
html = page.read_text(encoding='utf-8')
parser = Archive()
parser.feed(html)
assert rows and sorted(r['id'] for r in rows) == sorted(parser.ids)
assert len(set(parser.ids)) == len(rows)
assert parser.paths
print('成果与本地引用检查通过',len(rows),len(parser.paths))

for width in (760,1024,1440):
    actions = board.v.controls(Image.new('RGB',(width,620)),'pick',1,'',False,False,None)
    x,y,w,h = actions['library']
    assert x + w < actions['minus'][0]
    assert x >= actions['studio'][0] + actions['studio'][2]
b = board.Board()
assert b.project
with patch.object(board.os,'startfile') as call:
    b.command('library')
    call.assert_called_once_with(str(page))
print('原生画板三档宽度及模拟点击通过')

script = re.search('<script>(.*?)</script>', html, re.DOTALL)[1]
stub = """
const assert=require('node:assert/strict');
const input={value:''}, select={value:''}, output={}, empty={};
const fakeForm={querySelector:k=>({input,select,output})[k]};
const a={dataset:{cat:'场景'},textContent:'Map A'},b={dataset:{cat:'历史'},textContent:'Map B'};
const sections=[{querySelectorAll:()=>[a]},{querySelectorAll:()=>[b]}];
const document={querySelector:()=>fakeForm,querySelectorAll:()=>sections,getElementById:()=>empty};
"""
cases = """
assert.equal(output.textContent,'2 项');
select.value='场景';select.onchange();assert(!a.hidden && b.hidden && sections[1].hidden);
input.value='map b';input.oninput();assert(!empty.hidden);
select.value='';select.onchange();assert(a.hidden&&!b.hidden);
input.value='';input.oninput();assert(!a.hidden&&!b.hidden&&empty.hidden);
"""
subprocess.run(['node','-'],input=(stub+script+cases).encode(),check=True)
print('分类、搜索、无命中、清除筛选脚本通过')
