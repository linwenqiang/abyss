from pathlib import Path
import re,zipfile,hashlib,json,sys
w=Path(__file__).resolve().parent
o=w.parents[1]/'outputs'
sys.path.insert(0,str(w.parent))
from handoff import merge_f7
rows=merge_f7('03.2.2',[['bottom','鼠标推到屏幕下沿','窗口不挡，鼠标不跑出'],['pan','上下推边，再反向','到边有提示，反向能走']])
assert len(rows)==6
log=json.loads((w/'receipt.json').read_bytes())
assert not log['pending'] and len(log['items'])==2
folder='Y3-Abyss-Demo0322'
stage=w/'release'/folder
with zipfile.ZipFile(w/'checked.zip','w',zipfile.ZIP_DEFLATED,compresslevel=4) as z:
 for p in sorted(stage.rglob('*')):
    if p.is_file() or not any(p.iterdir()):z.write(p,p.relative_to(stage.parent).as_posix())
assert (w/'checked.zip').read_bytes()==(o/(folder+'.zip')).read_bytes()
print('PASS final repack identical',hashlib.sha256((w/'checked.zip').read_bytes()).hexdigest())
v=o/'来自深渊-版本清单.md'
backup=w/'previous.md'
if not backup.exists():backup.write_bytes(v.read_bytes())
old,road=backup.read_text(encoding='utf-8-sig').split('## 一张地图要走到哪里',1)
road=road.replace('**03.2.1 局内反馈**','03.2.1 局内反馈').replace('| 建议下一版 | 03.3 转角与入口','| 已交付，待试玩 | **03.2.2 统一控制台与战斗界面** | 在同一个面板调镜头、做验收，空出技能和物品格 | 拖动不误走，切页保留判定，受击与头像信息同步 |\n| 暂缓 | 03.3 转角与入口').replace('## 旧版本留档','## 旧版本留档\n\n<details><summary>03.2.1 局内反馈</summary>\n\n'+old.replace('# 来自深渊 · Demo 03.2.1','### Demo 03.2.1')+'\n</details>').replace('上方 03.2.1 为准','上方 03.2.2 为准')
head="""# 来自深渊 · Demo 03.2.2

[开始试玩](开始试玩-统一控制台.lnk)　·　[独立压缩包](Y3-Abyss-Demo0322.zip)　·　[版本总览](来自深渊-版本总览.png)　·　[生产记录](生产记录-03.2.2.md)　·　[交付看板](项目协作/交付看板.md)

**建议先看 F7 第 3 至 6 项。** 这一版接入了试玩控制台 04 和战斗界面 03。场景、战斗规则和建筑摆放沿用上版。原有建筑摆放问题按要求暂缓，第 6 项先看建造入口、选项与取消是否还可用。

## 同一块面板

- F7 看验收清单，F8 调镜头。按当前页的快捷键可隐藏。左侧切页，标题栏可拖动，箭头折叠。通用工具里可查看当前窗口和快捷键。
- 视距与回中时间可拖动或输入数值。松开提交一次，Esc 取消，数字框用回车提交。推边关闭时速度变灰，重开推边会恢复原档位。撤销针对镜头参数。
- 本机入口沿用视距 4200、推边快档、即时回中、长按跟随。上一版入口和已有反馈保持原样。本轮六项从待测开始。点选通过或未通过，再点撤销该项，切页和重开保留记录。各解压目录分别保存。

## 本版 F7

| 序号 | 操作 | 预期 |
|---|---|---|
"""+''.join(f'| {i} | {a} | {b} |\n' for i,(_,a,b) in enumerate(rows,1))+"""
## 战斗界面

底栏显示角色头像、实际攻击与生命，技能和物品空位保留。左键头像选回英雄，左键小地图移镜。右下上排为 M 移动、S 停止、空格放怪或攻击、B 建造，下排为 R 重开。右键地面移动，右键敌人攻击。

## 验收与下一步

- [x] 两项已按同版题表登记。37 张图片、裁切、地图依赖和内嵌脚本已核对。6 种尺寸 × 2 条输入路径各 237 项通过。
- [ ] 进 Y3 核对贴图加载、字形、血条、真实小地图、拖动捕获、窗口显示和本机反馈。尚无本版玩家判定。
- [ ] 下次优先读本版 F7，按实际反馈决定是否修界面。建筑摆放及 03.3 暂缓。建议 High。

"""
v.write_text(head+'## 一张地图要走到哪里'+road,encoding='utf-8-sig')
rules=o/'项目协作/Y3-开发.md'
s=rules.read_text(encoding='utf-8-sig').replace('03.2.1 用 '+chr(96)+'python -B work/demo0321/report/read_feedback.py'+chr(96)+' 读取快捷方式所指地图','03.2.2 用 '+chr(96)+'python -B work/demo0322/report/read_feedback.py'+chr(96)+' 读取「开始试玩-统一控制台」的六项判定。03.2.1 的旧入口仍用对应 demo0321 下的读取工具')
rules.write_text(s,encoding='utf-8-sig')
s=(w.parent/'demo0321/overview.py').read_text(encoding='utf8')
s=s.replace('DEMO 03.2.1    /    候选   03.3','DEMO 03.2.2    /    单人试玩').replace('03.3  转角与入口','下一步  复核反馈').replace('03.2.1  已交付','03.2.2  已交付').replace('03.2.1   增加边界提示，F7 直接记录试玩问题。','03.2.2   合并试玩控制台，更新头像、生命条和指令区。').replace("'建筑与施工','待实机'","'建造与战斗界面','待试玩'")
a=s.index("label(L,256,");b=s.index("seg([(L,744)",a)
s=s[:a]+"""label(L,256,'本版先试什么',35,text,'s',space=2)
label(1776,260,'03.2.2',23,gold,'r','r')
seg([(L,306),(1778,306)],line)
for i,(key,title,desc) in enumerate([
 ('F8','镜头调试','拖动或输入数值，松开保存，Esc 取消。'),
 ('F7','验收清单','切换页面，检查上一项判定有没有保留。'),
 ('B','战斗底栏','指令在右下角，技能和物品格子留空。')]):
    y=334+125*i
    rect(L,y,L+75,y+73,'#23393E',brass,1)
    label(L+38,y+36,key,29,gold,'b','c')
    label(L+103,y+14,title,25,text,'b')
    label(L+103,y+57,desc,22,muted,'r',cap=559)
label(L,704,'本版先看建造入口。建筑摆放问题按要求暂缓。',22,grey,cap=666)
"""+s[b:]
s=re.sub('^tests=.*$',"tests=['贴下沿，鼠标留在游戏内。','推到边界有提示，反向能回来。','F8 拖视距、关推边，速度变灰。','F7 做判定，切到 F8 再回来。','受击后点头像，血量正确，不误走。','技能格留空，按 B 仍能打开建造。']",s,flags=re.M)
(w/'overview.py').write_text(s,encoding='utf8')
