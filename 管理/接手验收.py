"""用临时项目演练自动归档，正式队列只读。"""
from pathlib import Path
import tempfile,os,sys,subprocess,shutil,json,re,hashlib,zipfile
from urllib.parse import unquote
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'work'))
import handoff as h
db=h.load_db()
rows=h.read(root/'管理/成果.json')
for row in rows:
    for name in row['files']:assert (root/name).is_file(),name
for t in db['items'].values():assert not h.drift(t),t['id']
for who,keys in [('开发',['dev-0333','current']),('美术',['ui-v01-outpost','ui-v01-entry-light']),('策划',['plan-v01-outpost']),('模型哥',['model-builder-03']),('项目看板',['ui-hud-03']),('总控',['current'])]:
    result=subprocess.check_output([sys.executable,'-B',root/'work/岗位.py','查看',who],cwd=root/'管理',encoding='utf8')
    assert all(k in result for k in keys),who
    print(who,'入口通过')
with tempfile.TemporaryDirectory(dir=root/'work/临时') as temp:
    temp=Path(temp)
    for f in ['work/handoff.py','管理/归档.py','管理/决定.json','管理/看板.py','管理/看板模板.html','work/handoffs/queue.json','AGENTS.md','outputs/来自深渊-版本清单.md']:
        (temp/f).parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(root/f,temp/f)
    for f in set(k for r in rows for k in r['files'])|set(k for t in db['items'].values() for k in t.get('package',{})):
        p=temp/f
        p.parent.mkdir(parents=True,exist_ok=True)
        if not p.exists():shutil.copyfile(root/f,p) if (root/f).stat().st_size<3200000 else p.touch()
    (temp/'管理/补充').mkdir()
    (temp/'管理/补充/test.json').write_text(json.dumps({**rows[0],'id':'test-new','title':'新增档案测试'}),encoding='utf8')
    (temp/'outputs/项目协作').mkdir(exist_ok=True)
    # This identity exists only in the isolated fixture.
    import uuid
    uid=str(uuid.uuid4())
    rules=temp/'AGENTS.md'
    rules.write_text(rules.read_text(encoding='utf-8-sig').replace(h.roles()[h.DEV],uid),encoding='utf8')
    subprocess.run([sys.executable,'-B','work/handoff.py','refresh'],cwd=temp,env=dict(os.environ,CODEX_THREAD_ID=uid),check=True)
    assert '新增档案测试' in (temp/'成果库.html').read_text(encoding='utf8')
    assert h.read(temp/'work/handoffs/queue.json')==db
    print('隔离交接自动更新成果库通过')
assert h.load_db()==db
links=0
bad=[]
for p in [root/'README.md',root/'AGENTS.md',*list((root/'管理').glob('*.md')),*list((root/'outputs').rglob('*.md')),*list((root/'outputs/美术').rglob('*.html'))]:
    s=p.read_text(encoding='utf-8-sig',errors='replace')
    for a in re.findall(r'\]\(([^)\n]+)\)' if p.suffix=='.md' else r'''(?:href|src)=["']([^"']+)''',s):
        if re.match('^(?:https?:|data:|thread:|#|javascript:|mailto:)',a):continue
        url=unquote(a.split('#')[0].split('?')[0])
        if len(url)>350:continue
        links+=1
        if not (p.parent/url.removeprefix('file:///')).exists():bad.append([str(p.relative_to(root)),url])
sdk=[r for r in bad if '/script/y3/' in r[0].replace(chr(92),'/')]
print('随包 SDK 指向未分发文档',len(sdk))
bad=[r for r in bad if r not in sdk]
print('文档与页面链接',links,'待复核',len(bad),bad[:6])
print('交接待核',h.check(db))
