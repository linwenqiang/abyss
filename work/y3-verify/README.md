# Y3 默认 L3 验真入口

这套工具给 V0.11 Native-9101 的 36 步操作做回归。每次创建独立副本，跑完保留检查结果、输入回执、两路图像、时间和回收记录。[对比报告](../../outputs/Y3高效验证体系对比报告.md)说明适用范围和实测数据。[本机实证页](../../outputs/y3-verify-rd/index.html)可逐条点回原图。

## 新版本先做什么

依照[验真阶梯](../../Mono/AI参考/工单与验真命令.md)，先分别记录 L0 构建、L1 离线回归、L2 新行为场景重放。随后按下列两条线验 L3，合入前另跑 [Native 完整性和主仓状态检查](../merge-gate/README.md)。当前代码固定在 Native-9101，换 outputs 路径不会切换版本。先完成文末[适配清单](#适配下一版)，旧版报告不可抵新版本验收。

1. **操作与判定**。通读本页隔离条件。授权且空闲时先用 fast 排查，再以无注入的 `--capture paired --strict --run` 作默认 L3 验收。核对 36 步动作与回执、30 Hz 战斗采样时间和局部特写、七组引擎与窗口原图、重开状态、进程回收。留存运行标识、包哈希、report.html 和原始证据。逐项处理 review，失败修复后重跑，incomplete 必须补采。占用、无授权或隔离失败时记录「L3 实机未跑」及原因。
2. **原图与实机**。预先锁定同版批准原稿和取景点。使用 2560×1440 无边框、4200 视距，先核对同检查点双源的时序、遮挡和裁切，再按原像素 1:1 并排原稿和实机局部。逐组提交调试台展开、折叠、左上主角卡、中下英雄底栏和射击塔，缺图单独补采。检查文字与图标清晰度、边缘锯齿、材质纹理和明暗层次、塔身轮廓与地面分离、怪物朝向和受击动作。不得靠拉近镜头、放大锐化掩盖 4200 下的细节损失。记录原稿路径、帧号、差异、返工和复测结果，交制作人签字。自动判官通过只覆盖已编码断言，L4 手感另报。

## 从项目根运行

Windows 普通权限，Python 3.13、Node 26、.NET 8 Windows Desktop、Lua 5.4。当前环境用 Python 3.13.17、Node 26.14、.NET SDK 8.0.425。依赖版本在 [requirements.txt](requirements.txt)。仓库既有工具另需用户目录下的 `Documents/deepseek-harness/default-workspace/y3-research/y3-helper/src/tools/gmpGenerate.ts` 和 `.vscode/extensions/actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe`。

授权包在当前仓或上一级的 `outputs/V0.11/Y3-Abyss-V011/Native-9101`。也可用 `--outputs <授权 outputs 目录>` 指定路径。不要指向编辑器工程或玩家存档。

```powershell
# 无 Y3。复验原测试，再检查私桌不可见窗口的消息目标保护
python -B -X utf8 work/y3-verify/offline.py --legacy
python -B -X utf8 work/y3-verify/run.py --self-test
python -B -X utf8 -m unittest discover -s work/y3-verify -p "test_*.py"

# 只构建。检查原包、贴图、模型和 GMP 脚本段
python -B -X utf8 work/y3-verify/run.py

# 日常快测。保留首尾两组双源、中间五个窗口局部和短时战斗序列
python -B -X utf8 work/y3-verify/run.py --capture fast --run

# 验收候选。七组双源全图，加短时战斗序列。待复核项也会返回 1
python -B -X utf8 work/y3-verify/run.py --capture paired --strict --run

# 只读本任务的桌面及进程标识，验证是否已回收
python -B -X utf8 work/y3-verify/cleanup_check.py
```

每条实机命令都先查同名客户端、可读的当前 Codex 额度和授权副本。遇占用会退出，等该会话自行结束后再试。禁止关闭别人的实例。隔离检查失败即停，不要切回前台。详见 [实机隔离](../../Mono/规范/实机测试隔离.md) 与 [视觉验收](../../Mono/规范/实机视觉验收.md)。

工具只在自己的非活动桌面向本次窗口发送限定消息。鼠标按下、抬起和游戏快捷键经过 Y3。系统光标在该桌面无法可靠命中，测试副本用本地按键包传递坐标，在事件边界补世界投影与两处控件分发。不要把结果用于证明物理鼠标、原生焦点、原生 UI 穿透或系统级输入。建造和扩槽走正式脚本。开局条件和重开使用调试注册表。

### 看结果

每次有单独的 `work/y3-verify/runs/p0_<16位标识>/`。先打开命令最后给出的 `report.html`。单次原始记录仅留本机。无需重开 Y3 就能离线复判。

```powershell
# 以下使用本次匿名盲审的未注入对照 B
$sample = 'work/y3-verify/runs/p0_97a7f221fe7348fd'
python -B -X utf8 work/y3-verify/judge.py $sample --save
python -B -X utf8 work/y3-verify/judge.py $sample --strict
```

| 结果 | 默认退出码 | 使用方式 |
|---|---:|---|
| `passed` | 0 | 已检查的范围内没有异常 |
| `review` | 0 | 需复核。加 `--strict` 返回 1。当前原逻辑就有两项，禁止把默认零码当成发布批准 |
| `failed` | 1 | 业务或视觉断言失败。负例运行也应返回 1，核对具体失败项 |
| `incomplete` | 2 | 样本不全、回执不一致或关键证据失效。启动前门禁拒绝也返回 2 |
| `timing_only` | 采集 0，复判 2 | 持续全屏计时对照。严格采集返回 1，不能代替验收 |

`result.json` 保存所有失败的观察值、判据与两项独立风险。检查量包括多次验证同一条守恒关系。运行结果中 `checks` 表示执行次数。出现中断先看 `90.session`、`engine.log` 和控制台，未走到判定阶段可能没有结果文件。脚本绝不自动重试不可信的实机样本。

| 文件 | 含义 |
|---|---|
| `manifest.json`、`checksums.json` | 原地图、测试 GMP 和工具标识，采集输入逐文件摘要 |
| `90.session` | 私桌名、原活跃桌面、本次进程号、窗口交叉检查和回收状态 |
| `input.csv` | 无表头。动作号、驱动毫秒、类型、x、y、Windows 消息号、wParam、lParam、进程号 |
| `engine.log` | 真实引擎脚本日志。检索 `LAB_INPUT`、`RD_KEY`、`RD_CURSOR`、`RD_BUTTON`、`RD_STATE`、`RD_WOOD`、`RD_TICK` 和 `HIT` |
| `windows.csv` | 无表头。图号、检查点、调用／采到／写完的毫秒、裁取框 x y w h、客户区 w h |
| `e*.png`、`w*.png` | 引擎原图、同检查点窗口图。两者可差一帧，比较画面与标记 |
| `b*.png`、`*-stamp.png` | 短时战斗窗口原始局部和从同一缓冲区分离的时间标记 |
| `p*.png` | 只在计时对照中保留的额外原始全屏轮询 |

### 复测反例

```powershell
# 每条独立运行。预期只命中命令中同名的一项，正常返回 1
python -B -X utf8 work/y3-verify/run.py --run --capture paired --fault hitbox
python -B -X utf8 work/y3-verify/run.py --run --capture paired --fault label
python -B -X utf8 work/y3-verify/run.py --run --capture paired --fault turn

# 将上述 paired 改为 fast 可复测快速模式。下方为全屏采集计时
python -B -X utf8 work/y3-verify/run.py --run --capture legacy

# 两个前期实验。只探测未经坐标适配的事件，再校准真实控件
python -B -X utf8 work/y3-verify/run.py --run --scene probe
python -B -X utf8 work/y3-verify/run.py --run --scene calibrate
```

离线回放本次研究用 [cases.json](cases.json) 对应的本机原始运行目录。`compare.py` 会重新读证据并核对两轮盲审输入，自动判定完成后才对照注入真值。盲审者的回答是已发生的记录，重复命令只复算分数。

```powershell
python -B -X utf8 work/y3-verify/compare.py
python -B -X utf8 work/y3-verify/dashboard.py
```

在其他机器上，Git 提供代码和[结果索引](evidence/summary.json)。要离线复算本次历史，需同时保留对应 `runs` 原始证据、盲审目录和映射。要测新样本，直接运行单轮命令。在三种模式中，快测和双源各执行 242 项重复检查，持续全屏省略三项窗口动作检查。新一轮盲审可用 `blind_pack.py <4 个 paired 运行标识> --out <新目录>` 生成乱序证据，映射写在目录旁边，禁止把映射一起交给审查者。

无本机历史样本时，单元测试只跑独立部分。设置 `$env:Y3_VERIFY_SAMPLE` 为新采的未注入 `fast` 或 `paired` 目录后重跑，即可启用实机证据反例。无历史盲审包时，针对盲审记录的一项测试会跳过。可选 `--legacy` 依赖 0331/0332 两份历史 ZIP 与相机样本，有缺失时只执行 `offline.py` 的 V0.11 测试并单报历史项未复验。

归档入口 `snapshot.py` 将本次历史对照的结果、事件摘录和回收信息重新导出到受版本控制的 `evidence/`，只在有意更新这份实验档案时运行。常规验收只写本机运行目录。

### 在新工作树完整复跑 28 项离线测试

将 `Y3_VERIFY_ARCHIVE` 指向含 cases.json 所列 B 样本目录、hybrid.json 和 hybrid/ 的既有 runs 根。仅单测读该路径，临时文件仍留在本工作树。显式指定的档案缺失会报错。另设的 Y3_VERIFY_SAMPLE 优先于默认 B 样本。仅当输出 28 项 OK 且无跳过才算全量复验。

```powershell
$env:Y3_VERIFY_ARCHIVE = 'D:/archive/y3-verify/runs'
python -B -X utf8 -m unittest discover -s work/y3-verify -p "test_*.py"
Remove-Item Env:Y3_VERIFY_ARCHIVE
```

## 适配下一版

1. 在独立工作区对照新包和旧包。先复核 [run.py](run.py) 的来源、客户端、地图、构建清单与资源数，再更新 [evidence.py](evidence.py) 的版本门禁。名称保持静态不能代替内容核验。
2. 在 [install.py](install.py) 逐条查输入适配位置。每个锚点只许命中一次。保持 [rd_input.lua](rd_input.lua) 只负责输入边界和观测。检查 P 和 HIJKLNOU 仍为空闲按键。
3. 在 [suite.lua](suite.lua) 写操作和等待条件，在 [judge.py](judge.py) 用独立设计值写期望。新增动作一起更新事件顺序、按键白名单、回执数和重开后的断言。
4. 更换美术或分辨率后重新标定 [Window.cs](Window.cs) 和 [evidence.py](evidence.py) 的取景框，核对文字锚点、敌人头部颜色和完整运动轨迹。此版颜色判据只覆盖模型 134255819、4200 视距和本场景朝向。
5. 运行一次无注入基线和三种反例，先处理证据不全及意外失败。正式验收保留双源原图，按项目要求另行确认物理输入与主观观感。不要把带探针的副本交给玩家。
