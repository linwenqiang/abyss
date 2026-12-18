from pathlib import Path
import shutil,zipfile
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
dest=out/'Y3-Abyss-Demo02'
shutil.copytree(w/'Abyss02',dest/'Abyss02')
(dest/'Play.cmd').write_bytes((out/'Y3-Abyss-Demo01/Play.cmd').read_bytes().replace(b'Abyss01',b'Abyss02'))
(dest/'先看这里.txt').write_text("""来自深渊 · Demo 02 第一版 · 单人空地
完整解压后运行 Play.cmd。使用本机 E 盘的 Y3 2.0，Windows 可能要求管理员确认。
先试鼠标推边、中键拖动、左键点小地图。单按 F1 选人，快速双按 F1 回中。
空格放怪。右键点钳子攻击、点草地撤退。M 后左键强制移动，S 停止，R 重开。
请留意镜头是否抢回、钳尖与旁边草地是否好区分、底栏是否点穿。界面美术仍在迭代。
""",encoding='utf-8-sig')
with zipfile.ZipFile(out/'Y3-Abyss-Demo02.zip','x',zipfile.ZIP_DEFLATED,compresslevel=4) as z:
 for f in dest.rglob('*'):
  if f.is_file() or not any(f.iterdir()):z.write(f,f.relative_to(out).as_posix())
with zipfile.ZipFile(out/'Y3-Abyss-Demo02.zip') as z:
 assert z.testzip() is None
 z.extractall(w/'unzip')
