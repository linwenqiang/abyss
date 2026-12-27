# AI 游戏开发与 Y3 画面验收调研

**建议先让 AI 能解释一次交战，再决定是否更换录屏工具。** 以《雨隙守口》为例，截一张塔在发光的图，查不出塔打了谁。只看扣血日志，又无法判断玩家有没有看见箭往哪里飞。其他项目最值得借鉴的做法，是让同一件事留下几种可以互相核对的记录，并且把“发生过”和“玩家看得懂”分开判。

本报告依据公开的游戏制作案例、引擎文档、源代码、论文和本项目已有记录。没有在本机安装、启动、导入或执行测试。文中“已有”指本项目有实现或历史证据，“可借”指方法或文件格式可以沿用，“待适配”指依赖本地版本、引擎或隔离环境。别的引擎中已发布的工具，不等于 Y3 插件。

## 八类问题与可迁移程度

| 问题 | 其他项目的处理方式 | 《雨隙守口》最有价值的用法 | 可迁移程度 |
|---|---|---|---|
| 01 画面真实性 | Coplay 区分单相机与合成帧，Hera 区分编辑器和运行窗口 | 标清图像来源、实际像素尺寸、HUD 和世界层是否齐全，原图与带注释副本分开 | 记录方式可借，最终窗口一致性待证 |
| 02 时间真实性 | Codex 按操作分段观察，UE 按事件回看，CARLA 给传感器数据标注产生帧 | 用一次射击的起止时段定位前、中、后画面。请求、逻辑、渲染时刻各记各的 | 事件已有，渲染帧标识待证 |
| 03 对象真实性 | GameDriver 查询实例，SWE-Game 给对象绑定玩法角色 | 分清塔身、弓臂、实际受击者和第一只怪，记录跨版本可识别的角色和本局实例 | 本项目已有大部分字段 |
| 04 环境一致性 | Unity 按图形环境取基准图，Godot 案例区分进程与存档 | 试玩、采集、性能副本分开。标清镜头、视口、输入路径、素材版本和初始状态 | 可直接沿用比较方法 |
| 05 AI 视觉理解 | Roblox 按需录视频，Hera 做图像初筛，FLIP 给出变化区域 | 整屏看守口关系，原像素裁片看细节，短片看箭迹与遮挡，程序辅助量尺寸 | 已有图片可用，FLIP 为离线候选 |
| 06 三维空间理解 | Roblox 补机位，UnrealCV 输出对象掩码与深度 | 先把玩法位置投到屏幕，再辨认遮挡。诊断机位和玩家 4200 镜头分别判断 | 投影已有，逐像素可见性待证 |
| 07 美术生产 | Unity 将颜色、法线与材质属性分开，Y3 提供子网格资源映射 | 对每块湿岩追溯源图、导入材质、运行模型和最终受光。地形依据通行关系单独处理 | 方法可借，具体导入工具待核版本 |
| 08 验收可靠性 | GameCraft-Bench 回放操作，SWE-Game 分开功能与视觉评价 | 能不能挡、看不看得懂、像不像原稿分别回答。未拍到的动作保留为未知 | 判据可直接借，定版由制作人决定 |

## 最接近本项目的 Y3 资料

**同引擎实例。** [WindXRan/y3td](https://github.com/WindXRan/y3td#readme) 是一款用 Claude Code 参与制作的自动战斗守波项目。作者介绍了 UI 树路径校验、运行中热更、面板截图和操作结果核对。值得借的是可追溯到控件的检查方式。公开说明未证明它能在非活动独立桌面验证三维战斗画面，也没有足够资料支持照搬作者宣称的效率提升。

**Y3 已经有可参考的分工。** [y3-maker-config 的自动化说明](https://github.com/y3-editor/y3-maker-config/blob/main/skills/y3-auto-test/SKILL.md)把物编数据、UI 结构、运行态查询、按路径触发事件和截图分开。按路径触发能回答处理函数是否生效，不能说明真实鼠标能越过遮挡点中目标。其[精简模式](https://github.com/y3-editor/y3-maker-config/blob/main/rules/auto-test.mdc)允许省略截图、改查日志。沿用时要给视觉结论保留证据，缺图只能判断逻辑。没有证据说明 C05 使用了该精简模式。

**现成素材工具值得优先查。** [Y3 资源导入说明](https://github.com/y3-editor/y3-maker-config/blob/main/skills/y3-resource-import/SKILL.md)列出 `get_model_import_materials`、`get_model_animations` 和 `import_editor_fbx_model`。它描述了怎样先查可选内置材质，再用 `resource_map.json` 把贴图、材质与动画绑定到子网格。适合追踪菌伞薄缘、塔身和弓臂各用了什么。清单里的 ShaderGraph 标识不能证明用户可以自由编写着色器，也没有确认当前安装版开放这些工具。

**平面图和概念原画用途不同。** [图片生成地形](https://github.com/y3-editor/y3-maker-config/blob/main/skills/y3-gen-terrain-from-image/SKILL.md)先识别水陆连通与纹理，再处理装饰布局。这个版本不生成高度和悬崖。可以借它制作俯视通行草图，直接输入斜视原稿会把透视、遮挡和画在地上的反光混成地形信息。[地编模板](https://github.com/y3-editor/y3-maker-config/blob/main/skills/y3-terrain-template/SKILL.md)可连同碰撞整体复用，未支持局部融合。当前应保留第 40 版通行和正式资产，不能拿整图覆盖来替换局部水岸。

## 实际开发项目

同一句“我看到它了”，可能指编辑器里找到了对象、相机拍到了模型，或玩家在交战时看清了提示。下面五个案例说明这些判断各需要什么证据。案例来自开发者公开记录和工具源码，本次未复现实验，也未在 Y3 上测试。

### 《Voxel Velocity》怎样核对漂移加速时长

[OpenAI 的开发记录](https://openai.com/index/introducing-the-codex-app/)显示，Codex 用图像生成和网页游戏开发技能制作赛车游戏，反复试玩、补功能、修问题，任务要求三档漂移加速分别持续 0.7、1.1 和 1.5 秒。[网页游戏技能的历史版本](https://github.com/openai/skills/blob/30444aed500c00c85294d12074f6e3ee794f808a/skills/.curated/develop-web-game/SKILL.md)让 Playwright 分段输入，建议游戏提供可控的时间推进接口，要求逐段比对截图、位置和计时器等状态。以加速为例，触发前、加速中、效果结束时的速度与画面能相互印证。公开记录没有逐档计时结果，加速特效出现过也无法证明持续时间正确。

### 《Brick Platformer》的角色为什么跑起来会抖

[OpenAI 作者的迭代记录](https://developers.openai.com/showcase/brick-platformer)里，AI 先生成角色和场景，再用专门的跑跳动作帧替换镜像占位动作，后续才修掉角色跑动时上下错位的问题。作者还记录了反复调整平台间距，并在浏览器中验证通往顶部宝物的路线。对同一名角色，单帧能看清造型，连续跑动才容易发现脚底相对地面跳动，实际跳到目标平台又能验证动作与关卡是否配合。走通这一条路线，仍不能说明所有落点都合适。

### Roblox Studio 里看得见的摊位和买得到的水果

[Roblox 团队的演示](https://create.roblox.com/docs/videos/assistant-mcp-server-and-more-roblox-staff-q-a)中，助手为汽车旁的水果摊编写脚本和购买界面，首次试玩从日志找到错误，修正重启后通过虚拟点击买到苹果和橙子。另一段彩蛋活动演示里，镜头误入建筑内部，助手拉远查看全景，调整角度重新截图。[Studio 工具文档](https://create.roblox.com/docs/studio/mcp)还区分编辑、客户端和服务器状态，允许指定相机位置与目标。额外机位能帮助定位物体，玩家从常用视角能否发现它、走近后能否交互，仍需各自的证据。

### Coplay 的 Unity 插件为什么漏掉了整层界面

Coplay 的开源插件让 AI 在 Unity 中[围绕指定对象从六个角度取景](https://github.com/CoplayDev/unity-mcp/blob/beta/.claude/skills/unity-mcp-skill/SKILL.md)，但开发者发现，返回给 AI 的[游戏截图曾只拍到场景](https://github.com/CoplayDev/unity-mcp/issues/1039)，漏掉相机渲染后才叠加的界面。改用合成画面后，读取过早又产生了全透明图片。[修复记录](https://github.com/CoplayDev/unity-mcp/pull/1132)中，作者等到帧末再抓图，用洋红色面板验证合成图包含界面，同时确认指定相机的图仍不含该层。判断 Y3 底栏是否缺失时，如果连已知可见的界面标记都没被拍到，这张图就不足以证明底栏有问题。

### Hera 怎样区分 Godot 编辑器和正在运行的游戏

[Hera 作者](https://github.com/NotNull92/hera-agent-godot)展示了 Codex 在 Godot 编辑器中制作和检查一款 C# 塔防游戏。工具能分别指定编辑器与游戏进程，按相对物理帧回放输入，再按[运行时节点路径读取属性、检查预期值并截取游戏视口](https://github.com/NotNull92/hera-agent-godot/blob/main/docs/COMMANDS.md)。这让人能追查同名对象属于哪一局，区分编辑器里改了数值和游戏中真的发生了变化。作者也明确提醒，选对进程仍可能共用存档，前一局留下的资源会影响后一局的判断。

## 哪些办法已有成熟实现

### 让画面、对象和时间相互校验

- **UE Visual Logger** 在策略游戏示例中按 Actor 和时间查路径、状态快照与标记，能倒回罕见错误附近。[官方说明](https://dev.epicgames.com/documentation/en-us/unreal-engine/visual-logger-in-unreal-engine)。Y3 可以沿用按“谁、何时、做了什么”组织资料的办法，保留同一秒内所有攻击。日志时间线与最终视频是两份证据。
- **GameDriver MCP 和网易 Airtest/Poco** 分别代表游戏对象查询和界面控件定位。[GameDriver](https://gamedriver.ai/blog/2026/august/gamedriver-mcp-server)能在 Unity、Unreal 里读运行对象、属性与层级，并可导出层级离线查阅。[Poco](https://airtest.doc.io.netease.com/tutorial/3_Poco_introduction/)说明了为什么游戏控件树通常需要引擎侧接入。借用对象与画面相互核对的方法即可，不假定安装通用工具就能读取 Y3 世界。
- **CARLA** 是仿真案例。[传感器数据](https://carla.readthedocs.io/en/latest/ref_sensors/)包含采集帧号、时间和位姿，[同步说明](https://carla.readthedocs.io/en/latest/adv_synchrony_timestep/)提醒相机等 GPU 数据可能晚到。若 Y3 没有暴露同等帧号，就分记逻辑事件、截图请求、图中可见的标记和文件到达顺序。延迟未知时不强行平移一帧，也不把补拍的另一局拼成连续片段。
- **Windows Graphics Capture** 的 [CreateForWindow](https://learn.microsoft.com/en-us/windows/win32/api/windows.graphics.capture.interop/nf-windows-graphics-capture-interop-igraphicscaptureiteminterop-createforwindow)能按窗口句柄选目标，[SystemRelativeTime](https://learn.microsoft.com/en-us/uwp/api/windows.graphics.capture.direct3d11captureframe.systemrelativetime?view=winrt-28000)给出合成器时钟。它和 Lua 局内秒数没有现成的一一对应关系。微软的[桌面说明](https://learn.microsoft.com/en-us/windows/win32/winstation/desktops)区分活动输入桌面和其他桌面，以上接口没有承诺本项目私有桌面可稳定输出。保留候选，不能把一个窗口捕获结果称为用户显示器的实测结果。

### 判断哪些画面值得比较

[Unity 图形测试框架的源码](https://github.com/Unity-Technologies/com.unity.testframework.graphics/blob/master/Editor/SetupGraphicsTestCases.cs)按色彩空间、平台和图形 API 收集参考图。[UE 截图对照工具](https://dev.epicgames.com/documentation/en-us/unreal-engine/screenshot-comparison-tool-in-unreal-engine)能设置截图延时、容差和诊断用渲染通道。适合 Y3 的做法是分开三种比较。

| 比较对象 | 合理问题 | 容易犯的错 |
|---|---|---|
| 概念原稿和实机 | 道路是否指向来敌方向，防线前后能否辨认，冷暖主次是否一致 | 用全图相似度判定风格或玩法达标 |
| 同场景旧版和新版 | 对齐地标、角色与视口后，塔脚的湿痕改到哪里，旁边的路有没有被误改 | 把镜头漂移、粒子变化算成材质进步 |
| 同一局事件的前后画面 | 放墙后是否真的封路，射击时能否认出受击者，移镜后是否还能找到退路 | 用静帧或另一局同名文件推断过程 |

[NVIDIA FLIP](https://github.com/NVlabs/flip)是可独立处理现有图像的开源工具，可帮助定位渲染版本之间人眼可能注意到的差异。它不需要读取 Y3 进程。图像未对齐时不做逐像素裁决，出现差异也不能自动判断新版更好。通用视觉模型本身也有[精确空间定位和输入缩放限制](https://developers.openai.com/api/docs/guides/images-vision)，关键局部应保留未重采样的裁片，旁边放整屏定位。原始图不覆盖。

### 空间诊断与美术制作各有边界

[UnrealCV](https://docs.unrealcv.org/en/latest/reference/commands.html)可以从引擎取正常图、法线、深度和对象掩码。[NVIDIA Replicator](https://docs.omniverse.nvidia.com/extensions/latest/ext_replicator/visualization.html)区分类别和实例，前者指出“这里有巨蝎”，后者能区分“具体哪一只”。这类信息来自渲染器。Y3 的世界点投影可以告诉我们某只蝎子的脚点预计在哪里，给不出它被菌伞遮了多少。诊断框必须画在副本上，避免 AI 只看标注就断言玩家看得清。

[Unity 的 AI 材质制作案例](https://unity.com/blog/unity-ai-material-generator)把去光照底色、法线、平滑度、环境遮蔽等分开，球面查受光，方块查铺贴。[Roblox 纹理工具](https://create.roblox.com/docs/studio/texture-generator)展示了近看有差别、远看未必明显的例子。[BlenderAlchemy 研究](https://ianhuang0630.github.io/BlenderAlchemyWeb/)则让模型编辑材质节点和灯光，再根据渲染结果挑选下一次修改。后者是研究原型，可借鉴可回退的参数修改，不承诺自动生成可交付资产。

对湿岩，优先分辨“改了哪张图、哪一个材质采样了它、这个距离还看不看得见”。[Y3 论坛的导入说明](https://create-bbs.reckfeng.com/forum.php?mod=viewthread&tid=1405)给出一种常用 PBR 混合图的 R 粗糙度、G 金属度、B 环境遮蔽约定。不能仅凭文件名里的 `_m` 推断全部通道，也不能把 Unity 的平滑度直接当作粗糙度。最终以具体模板和实际绑定为准。项目 [C05 生成器](../../../work/art77/caps.py#L51)写入平坦法线，说明这条制作路径还没展示有起伏的法线效果，不能据此确定引擎上限。

## 三项研究怎样区分“能做”“能看”和“能判”

| 研究与证据等级 | 研究者实际比较了什么 | 对本项目的启发 |
|---|---|---|
| [GameDevBench，ICML 2026 正式版](https://proceedings.mlr.press/v306/chi26a.html) · [§4 与表 2](https://arxiv.org/html/2602.11103v2#S4) | 333 个 Godot 任务。提供编辑器截图工具和运行录像指导后，GPT-5.4 在 Codex 中首次通过率从 41.1% 到 52.0%。Gemini 3 Flash 在 Gemini CLI 中从 45.4% 到 44.1%。 | 视觉反馈能帮助部分开发助手，收益取决于模型和任务。指标针对开发任务，不能解读成还原度、验收准确率或 Y3 预期收益。 |
| [GameCraft-Bench，预印本](https://arxiv.org/html/2606.17861v1) | 140 个 Godot 任务。评估者单独启动游戏，用固定视口重放提交的操作，区分玩法、内容、视觉反馈与美术。案例中 AI 通过反复看渲染帧修正策略游戏单位位置和选中提示。 | 借独立回放和按场景判分。该研究给评审每秒取两帧，一帧相隔 500 毫秒，直接套用很容易漏掉 180 毫秒箭迹。提交者选的路线也可能绕过失败场面。 |
| [SWE-Game，预印本 §3、§4.4–4.5 和表 5](https://arxiv.org/html/2609.33678v1) | 100 款生成游戏的 1,200 条人工标注功能断言，执行检查的平衡准确率为 92.59%，视频视觉语言模型约 78.41%。另外，200 个片段的视觉评分与人的排序相关系数为 0.829。 | 逻辑交给运行状态和可重复判据，画面交给独立观察和人。排序相关性不能解释成 82.9% 的审美准确率。研究还用等时无输入对照，排除游戏自动推进造成的假成功。 |

这三个结果回答不同问题，不能拼成一个平均分。SWE-Game 还有一个接近本项目的现象。在参考视频有无的对照中，两款模型看视频后画面表现分都提高，内容构成分却都降低。环境更像雨夜和玩家真的能守住缺口，需要各自的证据。

## 把结论放回 C05 的一次射击

**第三波第一箭足以说明，拍到高清图和解释这次交战之间还差什么。** 以下只用归档记录，不推测未采到的实际帧。

| 已有证据 | 可以回答 | 仍不能回答 |
|---|---|---|
| [第三波记录](../实机还原77/原始证据/7784/记录.txt#L131)和[取样逻辑](../../../work/art77/defence.lua#L25) | 第一只巨蝎为 10000519。塔在 61.633 秒命中第二只 10000520，记录伤害 15。63.633 秒转向第三只 10000521。 | 帧索引只取首敌坐标。第三波 12 次命中里，前 8 次的实际目标都是另外两只。 |
| [箭迹实现](../../../work/art77/entry/C05/AbyssV02_40/maps/EntryMap/script/tower_ring.lua#L41)和[伤害代码](../../../work/art77/entry/C05/AbyssV02_40/maps/EntryMap/script/tower.lua#L80) | 开火时保存目标位置并在同次逻辑更新中结算伤害，箭迹投影到 CommandHUD，逻辑寿命阈值 180 毫秒。 | 这段逻辑不证明玩家看到了命中。隐藏整个 HUD 会影响审查对象，移动中的敌人也可能已经离开开火时的位置。 |
| [高清请求索引](../实机还原77/原始证据/7784/帧索引.csv#L15) | 第三波交战阶段（`fight`）的 11 次高清请求均未落在按日志推算的开火后 180 毫秒内。例如 62.033 秒的请求比第一箭晚约 400 毫秒。胜利画面另计。 | 截图请求和最终呈现时刻未严格配对。没有覆盖关键时段时，既不能说箭迹坏了，也不能说攻击反馈清晰。 |
| [试玩入口核验](../实机还原77/C05复核/入口核验.txt#L19)、[采集窗口](../../../work/art77/Private30.cs#L169)和[副本处理](../../../work/v02/isolate.py#L27) | 入口核验记录到全屏 2560×1440，采集路径调整客户区到 1672×941，部分鼠标和推边逻辑被替代。 | 不能拿自动场景的位置点击证明真实鼠标命中，也不能把入口核验结果推广到用户所有显示器。 |

### 一个容易被忽略的对象识别问题

[敌人](../../../work/art77/entry/C05/AbyssV02_40/maps/EntryMap/script/main.lua#L269)、[塔身和弓臂](../../../work/art77/entry/C05/AbyssV02_40/maps/EntryMap/script/tower.lua#L8)、[场景装饰载体](../../../work/art77/entry/C05/AbyssV02_40/maps/EntryMap/script/ecology.lua#L5)都使用过单位类型 `520020`。按这个物编编号认物会混淆三种用途。塔还由两个运行实例构成。现有塔代码已读回替换后的模型，可以沿用。

建议先写清“第三波第二只蝎子”和“第一座塔的弓臂”这样的玩法身份，再连到本局实例 ID、当前模型、位置、目标和事件。跨局比较按角色和事件找对应，不能假定实例号永远不变。[Y3 LuaLib](https://github.com/y3-editor/y3-lualib/blob/main/game/game.lua)提供世界点投影，本项目箭迹已经在用。镜头读取失败时应标未知，现有脚本回退到人物点可能掩盖自由镜头偏差。

### 同一件事可以给出三个不同的判断

1. **塔打中了吗？** 日志支持塔击中了第二只巨蝎并造成伤害。要判断建塔是否改变防线结果，可以借用对照思路，保持其余条件一致，只区分建塔动作。英雄会自动攻击，胜利本身说明不了塔的贡献。
2. **玩家看得出塔在打谁吗？** 先看没有标注的常用机位原图和事件短片，再对照目标 ID、前后位置和生命变化。诊断图里画对了箭头，也不等于原画面里能看清。现有高清请求对这一点证据不足。
3. **玩家看得懂这道防线吗？** 让未读作者说明的观察者指出来敌方向、墙口、支援位置和退路，再对照真实可走范围。保留[第三波人塔重叠反例](../守口还原02-复核/两轮实机还原复盘.md)。原稿人数和塔数尚未定为玩法要求，不自动写成验收条件。

## 取舍建议

| 顺序 | 具体取舍 | 为什么 |
|---|---|---|
| 先用已有资料 | 原始 PNG、帧索引和战斗日志按局次、对象、事件归在一起 | 可先识别拿错目标、取样落空或根本没有出现预期场面，不花时间重调贴图 |
| 最值得借到 Y3 的设计 | 对照 UE Visual Logger，点击一次事件就能看执行者、受击者、原始画面和缺失时段 | 本项目已经记录攻击时间、目标和伤害。仍缺受击者的逐时位置和能证明画面时刻的依据 |
| 可单独选用的现成工具 | NVIDIA FLIP 处理配准后的图像，Y3 公开资源映射格式管理导入 | 前者不碰游戏进程，后者先理清素材关系。二者回答的问题不同 |
| 先保留研究 | WGC 独立采集、逐像素对象掩码、深度与材质通道 | [项目留存的 Helper](../../Y3底层技术可行性与生产架构重评.md#连截图也有同类风险)与[采集脚本](../../../work/art77/defence.lua#L31)同用引擎截图路径，不能互为独立证据。还没有确认可用的第二路或渲染通道 |

**先借现成办法。** 每个争议只整理一组材料，包含原始整屏、关键部位原像素裁片、事件前后片段及同局对象表。注明版本、路线、视口、当前机位和未覆盖的瞬间。先盲看，再对日志。若已能从旧资料定位目标错配或采样空缺，不需要重建录屏系统才能做出判断。

**需要接入时优先复用 Y3。** 先利用已有攻击日志、模型读回、世界点投影、资源映射。对齐后的静态版本比较可以单独考虑 FLIP。跨平台重放、Unity 专用插件、逐像素 ID 和深度图都不能直接装进 Y3。公开的 [Unity Perception](https://github.com/Unity-Technologies/com.unity.perception) 也已明确停止支持，适合查方法，不宜作为新依赖。

**仍未解决的两个问题。** 同一 Y3 版本在非活动私有桌面和玩家窗口的最终画面是否一致，以及单张概念图能否在 4200 自由镜头下同时保住比例、湿岩和防线关系。公开资料无法替本项目证明。后续若另行开展实机工作，仍遵守[实机测试隔离规范](../../../Mono/规范/实机测试隔离.md)，不接管工作桌面，不采用户屏幕，不用桌面键鼠自动化兜底。本轮只形成调研文档，不更改工程或工单。


