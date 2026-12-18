from pathlib import Path
import hashlib,shutil,zipfile,sys
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
dest=out/'Y3-Abyss-Demo01'
src=w/'Abyss01'
def digest(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def check(root):
    return {f.relative_to(root).as_posix():digest(f) for f in root.rglob('*') if f.is_file() and '.log' not in f.parts}
def diff(a,b):return sorted(name for name in set(a)|set(b) if a.get(name)!=b.get(name))
expected=check(src)
assert len(expected)==705
delta=diff(expected,check(w/'RetryCold'))
assert len(delta)==3 and sorted(Path(k).suffix for k in delta)==['.gmp','.lua','.lua'] and {Path(k).name for k in delta if k.endswith('.lua')}=={'pointer.lua','field_hud.lua'}
assert not any((src/'maps/EntryMap/script/.log').iterdir())
print('final changes relative to engine run',delta)
assert not dest.exists()
dest.mkdir()
shutil.copytree(src,dest/'Abyss01')
cmd=(w.parent/'duel/src/Play.cmd').read_text(encoding='ascii').replace('Duel','Abyss01').replace('DUEL_', 'ABYSS_')
assert 'dp0Abyss01' in cmd and 'ABYSS_EXE' in cmd
(dest/'Play.cmd').write_bytes(cmd.replace('\n','\r\n').encode('ascii'))
guide="""来自深渊   /   Demo 01   空地训练场

先把整个压缩包解压，双击 Play.cmd。需要本机 E 盘的 Y3 2.0，Windows 可能会提示管理员确认。编辑时请打开 Abyss01 里的 header.project，入口为 EntryMap。

开场只有你。先连续右键点几处草地，观察绿色标记是否收拢到最后一次点击的位置。试试跑到画面边缘，让镜头跟上来。
按空格放出一只巨蝎。先放手看它靠近，它会主动进攻，你受击后会自动反击。
左键看双方数值。右键钳尖或身体锁定敌人，红色轮廓表示已下令，伤害数字出现才表示打中。
右键空地可以撤离。按 M 后左键选择落点，可以强制走到怪物附近。S 停下并暂停自动反击，空格下令进攻。
R 随时回到单人空地，Alt + F4 退出。

这一版只试单人操作。下一步先决定是否保留这套手感，再考虑加一处可采集的资源。
"""
(dest/'先看这里.txt').write_bytes(guide.replace('\n','\r\n').encode('utf-8-sig'))
archive=out/(dest.name+'.zip')
with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED,compresslevel=5) as z:
    for f in sorted(dest.rglob('*')):
        if f.is_file() or not any(f.iterdir()):z.write(f,f.relative_to(out).as_posix())
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    z.extractall(w/'unzip')
restored=w/'unzip'/dest.name
assert check(restored)==check(dest)
assert check(restored/'Abyss01')==expected==check(dest/'Abyss01')
assert not any((restored/'Abyss01/maps/EntryMap/script/.log').iterdir())
print('OK',archive,archive.stat().st_size,digest(archive),len(expected))
