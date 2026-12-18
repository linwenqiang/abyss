from pathlib import Path
import re
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
p=out/'来自深渊-版本清单.md'
base=w/'checklist02.md'
if not base.exists(): base.write_bytes(p.read_bytes())
t=base.read_text(encoding='utf-8-sig')
new="""# 来自深渊 · 版本清单

**当前交付　Demo 03 第一段墙，含 02.1 镜头调节**　｜　单人离线回归通过，待 Y3 试玩

[开始试玩](开始试玩-第一段墙.lnk)　·　[压缩包](Y3-Abyss-Demo03.zip)　·　[操作说明](Y3-Abyss-Demo03/先看这里.txt)　·　[版本总览](来自深渊-版本总览.png)　·　[生产记录](生产记录-03.md)

## 这轮只试两件事

1. **墙建在哪儿有区别吗？** 按 B，先在菱形附近找到「可建 · 拦路」，左键建好后等巨蝎来。按 R 重开，角色别动，把墙挪到来敌路线旁边，只显示「可建」时落下。比较两局它走的路线。右键取消预览。空格仍可直接开始旧版近距离战斗，距离不同，不作两局对照。
2. **能不能自己调到舒服？** 按 F8，改视距或推边速度，比较 A 和 B。选「采用 B」，看到「已保存」后试试 R 重开和退出再进。长按 F1 跟随，松开或自己移镜就停。控制台内的 B 是按钮，按键 B 会进入建墙。

## 当前验收

- [x] 已把项目执行规则写进共享目录，开发并行时间与真实反例写进生产记录。02 试玩包仍保留。
- [x] 离线验证了推边速度档、长按跟随、接管、双按回中、设置采用与撤销。独立 Lua 进程复核了读回和损坏回退。
- [x] 修复旧版误攻、误选和首包卡角。模拟中英雄和巨蝎均能绕行，隔墙挡伤。重开清理模型、路径与 45 个碰撞格。
- [x] 发布包两档尺寸、两条事件路径分别通过 116 项。另在 5,922 个合法落点模拟追击。模拟不包含游戏引擎的物理与渲染。
- [ ] Y3 真机确认墙体朝向、触碰墙边的路径、底栏与设置面板是否清楚，实际鼠标点钳尖、草地与设置按钮是否准确。
- [ ] Y3 实际退出重进、推边速度和切换窗口后松键。新版本读上版偏好尚无真实用户配置可验，暂未实现任意目录间自动迁移。
- [ ] 待美术分支确认交战画面后，再评估接入。当前是功能版。

**下一步建议**　如果墙位已能改变战斗体验，04 先让首波给一份材料，让玩家选补一道防线或强化自身，推荐 High。如果墙与控制台有问题，先做 03.1。普通尺寸或速度微调用 Medium，寻路及输入冲突用 High。

"""
t=new+t[t.index('## 一张地图'):]
t=t.replace('| 待做 | 03 选址与第一段墙','| 已交付，待实机 | 02.1 镜头调参 | 比较两种手感，选好后保存 | 退出再进和程序读回的值一致 |\n| 已交付，待实机 | 03 选址与第一段墙').replace('换个墙位，怪会绕行或撞墙，防守结果看得见','同一来敌点下，拦路绕行，偏放直追')
t=t[:t.index('这次调整了原路线')]+'## 以下为历史交付与原始设计目标\n\n'+base.read_text(encoding='utf-8-sig').splitlines()[4]+'\n\n'+t[t.index('## 02 第一版'):]
p.write_text(t,encoding='utf-8-sig')
for path in re.findall(r'\]\(([^)]+)\)',t):
 if not path.startswith('https:'):assert (out/path).exists(),path
s=(w.parent/'demo02/overview.py').read_text(encoding='utf8')
for a,b in [('当前   DEMO 02     /     候选   DEMO 03','当前   DEMO 03     /     候选   DEMO 04'),('03  选址与第一段墙     ·     推荐 High','04  第一笔投入     ·     推荐 High'),('自由镜头与界面','自由镜头与调参'),('人可以留在原地，镜头先去看路，回头还能点准钳尖。','含 02.1。按 F8 比较两组镜头设置，选好后保存。'),("第一段墙','待做'","第一段墙','待实机'"),('green,gold,grey,grey,grey,grey,gold','green,gold,gold,grey,grey,grey,gold'),('if i==1:', 'if i==2:'),('i<2 else text','i<3 else text'),('i!=1 else text','i!=2 else text'),('空地怎么看','墙建在哪儿'),('02  移镜示意','03  路线示意'),('02  试玩清单','03  试玩清单'),('02  已交付','03  已交付'),('战斗与重开已实测。移镜修正后待试玩，请试拖动、回中和点钳。','本轮离线回归通过。实际绕行、调节手感与重进恢复待试玩。')]:s=s.replace(a,b)
s=s[:s.index('# Map zoomed')]+"""a,b=mx+43,my+160
u,v=mx+276,b
for j in range(8):
    seg([(a+20+24*j,b),(a+32+24*j,b)],'#8BA9A5',2)
for j in range(5):
    rect(mx+146,my+75+j*34,mx+173,my+105+j*34,'#8F6C40',gold,2)
seg([(u,v),(mx+217,my+268),(mx+99,my+268),(a,b)],red,3)
poly([(a+10,b+18),(a+14,b+36),(a+25,b+29)],red)
spot(a,b);diamond(u,v,10,red)
label(mx+13,my+25,'正面拦路',21,gold,'b')
zx=1474
spot(zx+9,366);label(zx+39,366,'下潜者',24,text,'b')
diamond(zx+9,419,8,red);label(zx+39,419,'来敌与绕行路线',24,text,'r')
rect(zx,462,zx+18,481,'#8F6C40',gold,2);label(zx+39,471,'一段藤木墙',24,text,'r')
seg([(zx,507),(1778,507)],line)
label(zx,548,'第一局放在来路上。',22,muted)
label(zx,588,'按 R 重开，偏放一旁，',22,muted)
label(zx,628,'比较巨蝎走的路线。',22,muted)
label(L,698,'局部示意。两局保持角色位置相同，实际路径以试玩为准。',22,grey,cap=666)
"""+s[s.index('seg([(L,744)'):]
s=s[:s.index('tests=[')]+"""tests=['按 B 预览，右键可取消，左键建墙。','拦在中间会绕路，移开就能直追。','按住 F1 跟随，松开恢复自由观察。','按 F8 调整 B，切回 A 比较手感。','采用 B 后重进，检查设置是否保留。']
"""+s[s.index('for i,s in enumerate(tests)'):]
(w/'overview.py').write_text(s,encoding='utf8')

