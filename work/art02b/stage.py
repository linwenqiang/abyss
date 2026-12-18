from pathlib import Path
import hashlib,zipfile,stat,sys
root=Path(__file__).resolve().parent
src=Path(r'F:\AIspace\来自深渊\game\AbyssV3\ProjectName001\openspec\docs\production\runs\R1\final\R1-FernTrial-Final.zip')
def sha(a): return hashlib.sha256(a.read_bytes()).hexdigest().upper()
assert sha(src)=='18E031D43235CDC188D7128DDDF95C8937AFE3ACC834F2D7B018C727A17E9A46'
viewer='--viewer' in sys.argv
out=root/('Viewer' if viewer else 'Art02B')
script=out/'maps/EntryMap/script'
if not out.exists():
    out.mkdir()
    with zipfile.ZipFile(src) as z:
        for i in z.infolist():
            parts=i.filename.replace('\\','/').rstrip('/').split('/')
            assert parts[0]=='R1_FernTrial' and not stat.S_ISLNK(i.external_attr>>16)
            if i.is_dir() or 'lock' in parts or '.log' in parts or parts[-1].lower().endswith(('.cmd','.bat','.exe','.lnk','.ps1','.lock')):continue
            assert all(p and ':' not in p and p==p.rstrip('. ') for p in parts)
            dest=out.joinpath(*parts[1:])
            assert dest.resolve().is_relative_to(out) and not dest.exists()
            dest.parent.mkdir(exist_ok=True,parents=True)
            dest.write_bytes(z.read(i))
assert out.resolve()==out and script.resolve()==script
(script/'.log').mkdir(exist_ok=True)
assert not list((script/'.log').iterdir())
gmp=next(out.rglob('*.gmp'))
print('gmp',gmp,sha(gmp))
assert sha(gmp)=='79609F3B28EBFD2126A2EEC5E4DD0486871B499A9A31C13E00735D255F3C961B'
print('camera',list((out/'maps/EntryMap').rglob('9999.json'))[:3])
if (root/'instrument.lua').exists():
    body=(root/'instrument.lua').read_text('utf8')
    if viewer: body=body.split('-- CAPTURE ONLY')[0]+"end\ny3.game:event('游戏-初始化', start)\n"
    (script/'main.lua').write_text('local archive='+('false' if viewer else 'true')+'\n'+body,encoding='utf8')
print('main',sha(script/'main.lua'))
