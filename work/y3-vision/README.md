# Y3 视觉观察 · P0 静帧与 P1 战斗事件

## 开发回放

[雨隙守口原稿与第三波实机对照](../../outputs/美术/专项调研/雨隙守口开发回放/index.html)。运行结束自动检查 --actors 指定的对象，默认只查 hero。下方第二条命令可对已有目录独立复核。

适用于有相同 main、camera02、tower 和建造接口的 V0.2 授权输出副本。先确认来源、GMP 摘要及旁置脚本与资源。摘要只锁地图包。只读时先看现有证据。实测须遵守[实机隔离](../../Mono/规范/实机测试隔离.md)，只用下述入口，失败停测。去掉 --run 只构建。

```powershell
python -B -X utf8 work/y3-vision/replay.py work/y3-vision/guard.csv --source outputs/美术/实机还原77/C05/AbyssV02_40 --sha256 6189936CCFF304363BDF5C5CF1717DB546AA3E97556BE6DD790A9755CCCC05F2 --actors hero mast bow enemy --run
python -B -X utf8 work/y3-vision/route_check.py <本次目录> hero mast bow enemy
```

路线每行依次为相对秒数、动作、参数，按时间递增，最长 90 秒。支持 move 或 select 加世界 x,y，build 加槽位 1 或 3 和 x,y，pan 向右移镜、stop 停止、center 回中，focus 加 hero、mast、bow 或 enemy 和 1800 或 4200，shot 记录在场对象与两路原图。塔为最后建造的一座，敌人为首个存活者。镜头与取景需留稳定时间。只更换路径和摘要不能保证其他版本兼容。未知接口需要先适配，不能套用旧版结论。

守口对照用 guard-step.csv，只在第 54 秒追加一次移动。检查 route.json 中实际波次、战斗阶段、镜头和人物落点，逐帧看 e*.png 和对应窗口图。屏内投影不代表可辨认，窗口首图不保证同帧。原路线与改路线用于检查取景，改作品后应固定同一条路线复测。

## P1 · 从画面追到攻击事件

已接入 C05 第一波、单塔单敌前四击。[实机对照](../../outputs/美术/专项调研/Y3战斗观察P1/index.html)与[证据说明](../../outputs/美术/专项调研/Y3战斗观察P1/复测.md)。沿用下方隔离约束。普通权限，在项目根执行。

```powershell
# 离线读取已有证据。加 --export（放在目录之前）可重建同目录页面和 JSON
python -B -X utf8 work/y3-vision/timeline.py outputs/美术/专项调研/Y3战斗观察P1
python -B -X utf8 -m unittest discover -s work/y3-vision -p "test_*.py"
# 新建隔离副本实测。省略 --run 仅构建
python -B -X utf8 work/y3-vision/battle.py --run
```

输出为新 runs/p0_随机编号 目录，前缀复用隔离器约定。以 manifest.json 的 schema=battle-1 区分。每次运行自动建塔和墙，保留攻击逻辑。日志的 P1BEGIN 至 P1END 为观测区间，之后等待文件落盘，不将等待期攻击混入结果。失败时保留副本和日志，不用前一帧补缺。

引擎图与 PrintWindow 窗口图分别读取诊断色带，前 32 位为运行标识前缀，随后为状态序号及校验值。色带是诊断 UI，不能用于无标注的美术定稿。窗口图按首次读到请求后的样本和同一扣血阶段最接近的状态序号分别展示。后者可能早于请求。阈值是本场景的采集质量检查，不能解释为渲染延迟。地面投影纵轴换算为 1440 − Y。

timeline.json 中 engine / windows 的 state 从 1 开始，对应 states[state−1]。engine 的 first 和 window 是 windows 的零基索引。events 的 pre / post 是扣血前最后一次状态采样和扣血后即时采样的序号。before / after 直接读取伤害调用前后的血量。塔的两个实例并非两座塔。移植其他场景时须适配对象、事件、采样频率、模型和伤害断言。

## P0 · 紫菌静帧

在项目根使用普通权限。遵循[隔离规范](../../Mono/规范/实机测试隔离.md)和[视觉验收](../../Mono/规范/实机视觉验收.md)。隔离检查失败立刻停测。仅采指定游戏窗口，使用 PrintWindow 客户区与引擎 PNG。历史 WGC 在私有桌面返回空尺寸，V1 不依赖它。

```powershell
# 离线校验归档，无需游戏
python -B -X utf8 work/y3-vision/verify.py outputs/美术/专项调研/Y3视觉V1/复测
python -B -X utf8 work/y3-vision/test_vision.py
# 构建副本，不启动游戏
python -B -X utf8 work/y3-vision/observe.py --scene c05
# 启动一次隔离复测
python -B -X utf8 work/y3-vision/observe.py --scene c05 --prop 18 --near 1800 --offset -180 --run
```

当前已接入 C05。prop 为 layout.props 从 1 起的序号。18 号紫菌默认偏移世界 Y −180，其他对象默认 0。near 允许 1000 至 4100，步长 100。调参后重新运行。对象超出镜头边界或画面裁切时不要判通过。

每次输出到 runs/p0_随机编号。manifest.json 记录来源和构建，90.session 记录隔离，engine.txt 和 camera.txt 记录截图编号、逻辑秒、实例、目标 XY、焦点 XY、距离读数（该版本乘 100）。window.csv 依次记录窗口帧号、观察到的最新截图编号、单调毫秒、客户区宽高。pairs.json 只在检查通过后生成。e1–e4 分别为起点、目标、近景、返回，p 开头为独立窗口图。全图 RGB 平均绝对差达到 10/255 时需复查，阈值用于筛查，不代表美术评分。

V1 新记录含逐机位模型 ID 和实例 ID。旧 2K 归档仅作静帧尺寸回归，缺少模型读回。初测缺模型记录，按现行规则不能通过完整验收。近景设为 2000 时曾读回 19，未通过距离检查。

## 接入其他版本

- 依赖本机 Python、Pillow、Node、.NET 8 桌面 SDK、work/demo0322/audit/check.py 及其 y3-helper、已核实的 E 盘 Y3。离线复核只需 Python 与 Pillow 及原图归档。原图和构建包随本地快照保留。
- 新增类似 c05.py 的适配模块，在 observe.py 的 SCENES 注册。声明已授权的 SOURCE、SHA256、DEFAULT_PROP 和 TARGET。bind 仅在副本中绑定实例并返回模型及世界坐标和偏移。install 在场景就绪后接入 observe.lua，提供 player、hero、trace 和目标实例，关闭副本自带窗口调整。
- 当前启动器支持单个数字编号 GMP 的 EntryMap、现有日志路径、READY round= 和相同脚本封包格式。封包只许改变脚本块。不同地图结构或引擎版本先核实启动与隔离条件，再适配。禁止跳过版本和隔离检查。
- Private30.cs 继承原 art77 的私有桌面和 Job 隔离逻辑。Window.cs 只对核实后的客户区采样。新增场景须用该场景重跑四机位并审图。
