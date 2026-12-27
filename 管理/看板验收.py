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
import design_atlas
from itertools import combinations
from tempfile import TemporaryDirectory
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
assert len({r['id'] for r in rows}) == len(rows)
assert parser.ids == ['v02-plan','v01-arch','terrain-02','v02-ui29','v02-tower31','v02-f8']
assert set(parser.ids) <= {r['id'] for r in rows}
assert parser.paths
print('成果与本地引用检查通过',len(parser.ids),len(parser.paths))

for width in (760,1024,1440):
    actions = board.v.controls(Image.new('RGB',(width,620)),'pick',1,'',False,False,None)
    x,y,w,h = actions['library']
    assert x + w < actions['minus'][0]
    assert x >= actions['studio'][0] + actions['studio'][2]
b = board.Board()
assert b.project
assert {c['group'] for c in b.project} == {'主线','界面','射击塔','探索','世界','玩法','交互','美术'}
assert len({c['key'] for c in b.project}) == len(b.project)
assert all(c['path'] and c['path'].is_file() for c in b.project if c['style']=='picture')
assert all(c['style']!='archive' for c in b.project)
rules = [c for c in b.project if c['style']=='rule']
assert {c['key'].removeprefix('rule-') for c in rules} == set(design_atlas.OVERVIEW)
for c in b.project:
    if c.get('source'):
        src=(ROOT/c['source']).resolve()
        assert c['source'] in design_atlas.SOURCES.values() and src.is_relative_to(ROOT) and src.is_file()
    if c['style']=='rule':
        assert all(board.v.font(25).getlength(line) <= c['w']-50 for line in c['lines'][1:4])
        assert board.v.font(38,True).getlength(c['summary']) <= c['w']-34
for a,c in combinations(b.project,2):
    assert any(i[k]+i[j]<=l[k] for k,j in [('x','w'),('y','h')] for i,l in [(a,c),(c,a)]),(a['key'],c['key'])
with TemporaryDirectory(dir=ROOT/'work') as tmp:
    view=board.Board(base=Path(tmp),size=(1440,900))
    for action,group in [('world','世界'),('systems','玩法'),('input','交互'),('art','美术'),('future','探索'),('archive','主线'),('gallery','界面'),('review','射击塔')]:
        view.command(action)
        view.interrupt()
        for card in view.project:
            if card['group']==group:
                x,y,w,h=view.bounds(card)
                assert 0<=x<x+w<=view.width and 60<=y<y+h<=view.height-60,(action,card['key'])
    view.overview()
    assert view.refresh()
print('全貌规则、来源、布局和八区定位通过',len(rules))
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
