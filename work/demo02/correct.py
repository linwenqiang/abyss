from pathlib import Path
import shutil,zipfile,hashlib
w=Path(__file__).resolve().parent
o=w.parents[1]/'outputs'
p=o/'来自深渊-版本清单.md'
s=p.read_text(encoding='utf-8-sig').replace('实机画面','修正前实机画面').replace('- [x] 隔离实机用脚本移开镜头，角色留在原地，前后两张投影一致。模拟双按 F1 回到画面中央。绿色落点出现，角色走到了指定位置。','''- [x] 修正前隔离实机看到绿色落点、角色抵达、双按 F1 回中。移开视野后未自动拉回，但小地图视野框转向了。
- [x] 核对 SDK 后，把原地转向 camera_look_at 换成线性移动 camera_linear_move_duration。测试桩也改为拒绝转向调用，三条镜头路径离线通过。
- [ ] 修正版未再启动 Y3。固定朝向平移、回中、落点、首帧与按钮手感都待实机复验。下方战斗记录及实机图来自修正前版本。''').replace('正式包独立启动','修正前无探针包独立启动')
p.write_text(s,encoding='utf-8-sig')
f=w/'overview.py'
f.write_text(f.read_text(encoding='utf8').replace('移镜、回中、战斗和重开已实测。请试推边、拖动和点钳。','战斗与重开已实测。移镜修正后待试玩，请试拖动、回中和点钳。'),encoding='utf8')
dest=o/'Y3-Abyss-Demo02'
for rel in ['maps/EntryMap/script/camera02.lua',next((w/'Abyss02/maps/EntryMap').glob('*.gmp')).relative_to(w/'Abyss02')]:
 shutil.copy2(w/'Abyss02'/rel,dest/'Abyss02'/rel)
zpath=w/'revision.zip'
with zipfile.ZipFile(zpath,'w',zipfile.ZIP_DEFLATED,compresslevel=4) as z:
 for f in dest.rglob('*'):
  if f.is_file() or not any(f.iterdir()):z.write(f,f.relative_to(o).as_posix())
with zipfile.ZipFile(zpath) as z:
 assert z.testzip() is None
 z.extractall(w/'finalcheck')
for f in (w/'Abyss02').rglob('*'):
 if f.is_file():assert f.read_bytes()==(w/'finalcheck'/dest.name/'Abyss02'/f.relative_to(w/'Abyss02')).read_bytes()
zpath.replace(o/'Y3-Abyss-Demo02.zip')
