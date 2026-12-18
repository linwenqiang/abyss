from pathlib import Path
import re,shutil,runpy
from PIL import Image
w=Path(__file__).resolve().parent
o=w.parents[1]/'outputs'
ref=w.parent/'v011'
def read(f):return f.read_text(encoding='utf-8-sig')
f=o/'来自深渊-版本清单.md'
if not (w/'previous.md').exists():
    assert 'Demo 03.3.1' in read(f).splitlines()[0]
    shutil.copyfile(f,w/'previous.md')
    shutil.copyfile(o/'来自深渊-版本总览.png',w/'previous.png')
old=read(w/'previous.md')
head,road=old.split('## 一张地图要走到哪里',1)
s="""# 来自深渊 · V0.1 生存据点第一环 · Demo 03.3.2

[开始试玩](开始试玩-先建后战.lnk)　·　[独立压缩包](Y3-Abyss-Demo0332.zip)　·　[版本总览](来自深渊-版本总览.png)　·　[生产记录](生产记录-03.3.2.md)　·　[交付看板](项目协作/交付看板.md)

**进图可以一直准备，随时按空格放怪。** 初次默认为 0 秒等待，建造不再触发倒计时。也可以不造墙直接打。

## 用两局试试墙的位置

1. **先试空地。** 点顶栏的 2 只，按空格。站在起点，等它们靠近。先右键第一只，再右键第二只，看换目标后谁掉血。顶栏会记下第一次挨打的时间。
2. **按 R，换个布局。** 按 B，在建造列表里点减号调到 1 秒。按 Q 选墙，向东边箭头方向放一节。完工后不用再开菜单，沿上下方向接着放几节，横在巨蝎的来路上。按右键退出预览，走回标出的起点。用同样数量再开战，比较首次受击时间和退路。单节旋转仍占同样九格，实际拦路取决于几节墙摆在哪儿。
3. **试试中途改主意。** 预览中按 M 再左键点地面可以带着菜单走。按 T 转向。确认落点扣 1 木，走近才计工时。施工中右键取消退木，想反击再右键点怪。连放预览时右键点怪可直接攻击。完工后要按 R 重开换布局。

F8 直接调数量、来敌等待和施工时长。可点顶栏或用主键盘和小键盘 1 至 5，战中按 R 重开再选。设置延时后空格启动倒计时，再按跳过。也能点「立即来敌」。时长自动保存，R 保留数量和时长。设置 0 秒后，由你决定何时放怪。F7 和 F8 展开时可继续操作场地。

## F7 局内清单

各项初始待测，点「通过」或「未通过」记录，再点一次撤回。保留上一版的反馈和个人镜头参数。

| 序号 | 操作 | 预期 |
|---|---|---|
"""
rows=re.findall(r"\{'([^']+)','([^']+)','([^']+)'\}",read(w/'src/checklist.lua'))
assert len(rows)==6
s+=''.join(f'| {i} | {op} | {expect} |\n' for i,(_,op,expect) in enumerate(rows,1))
s+="""
## 目前进度

- [x] 03.3.1 玩家确认分开放墙、转向、绕行和重开。施工时长未通过。来敌和换目标虽有勾选通过，仍按口述和战斗日志复查。
- [x] 03.3.2 已交付单人独立试玩。完成从清单开着到下一局的离线回放。控制台、建造列表与顶栏同步，锁定切换后过滤旧攻击。已复测入口数量、预留区和没有预览模型的显示。
- [ ] 实机待验。重点看面板是否好找，连续建造是否方便，两只巨蝎靠在一起时能否打中想打的那只，以及改变整排墙的位置是否给你争取到了时间。
- [ ] 下一轮先读本版 F7 和口述，核对基础操作问题、重复返工和玩法反馈，建议 High。射击塔、采集、完整怪潮和大规模美术替换继续后置。

## 一张地图要走到哪里"""
road=road.replace('| 已交付，待试玩 | **03.3.1 自由筑墙**','| 已有试玩反馈 | 03.3.1 自由筑墙').replace('| 待做 | 04 第一笔投入','| 已交付，待试玩 | **03.3.2 先建后战** | 自由准备、连续建造，自己决定放怪时机 | 两局同起点比较拦路和换目标，重开不用重新调时 |\n| 待做 | 04 第一笔投入')
road=road.replace('## 旧版本留档','## 旧版本留档\n\n<details><summary>03.3.1 自由筑墙</summary>\n\n'+head.replace('# 来自深渊','### 来自深渊',1)+'\n</details>',1)
v=read(ref/'overview.py').replace('03.3.1','03.3.2').replace('自由筑墙','先建后战').replace('每节独立摆放，落位扣木，来敌和施工均可调。','进图先准备，连放木墙，选好数量再放怪。')
v=v[:v.index(" ('1/3',")]+""" ('B','进图就能建','列表加减工时。Q 选墙，完工后继续点地。'),
 ('F8','调整等待和施工时长','等待设为 0 秒，按空格立即放怪。'),
 ('1–5','选择巨蝎数量','先右键一只，再右键另一只，看哪只掉血。')]):
"""+v[v.index('    y=334'):]
v=v.replace('看红色准星选怪。试试被围攻时，能否建墙脱身。','按 R 换布局，回到起点比较第一次挨打的时间。')
v=v[:v.index('tests=')]+'tests='+repr([a+'  ·  '+b for _,a,b in rows])+'\n'+v[v.index('for i,s in enumerate(tests)'):]
(w/'overview.py').write_text(v,encoding='utf8')
runpy.run_path(str(w/'overview.py'))
im=Image.open(o/'来自深渊-版本总览.png')
im.thumbnail((920,630));im.save(w/'preview.png')
assert read(f)==old or read(f)==s+road
f.write_text(s+road,encoding='utf-8-sig')
print('checklist',len(rows),'rows')
