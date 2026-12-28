# 寒渊骨鲸 · 四层靶场样板

从这里运行。靶场复用主工作树 Native-9201 的授权副本、打包器及私桌守卫。编辑器沿用 work/art77/Private30.cs 已固定摘要和 work/v02/import32.py 的单实例校验。生成物只在本工作树 outputs/V0.14-pipeline，不提交源资产或媒体。

1. **契约**　intent.json 声明能力、1.2 秒前摇、四向零误差和同屏负载。数值仅用于本靶场。
2. **生产**　import_b4.py 核验 FBX 显式切线与参考缓冲摘要，crest.py 生成三道卷起的独立浪脊。ship.py 仅取导入后原生依赖并验证 T4H_B4H 和三张材质槽，校正模型轴向，写入物编双表。whale_motion.lua 负责方向与扫掠，whale_fx.lua 负责浪脊、音效和粒子，main.lua 管理玩家、时序、伤害与顶栏。
3. **验收**　probe.lua 仅拼入自动场景。accept.py 在母体 POOL 后注册五个独立插件，读取真实日志、双源原图和物编。静态判据与运行回执共同检查。report.py 核验冷启、诊断脚本差异和资源归属。使用 y3-vision 隔离守卫，未冒用 y3-verify 的旧版 36 步。
4. **沉淀**　实机发现设置寻路尺寸后实际半径仍为零，新增 native-body。逻辑朝向正确而鲸头偏轴，新增 mesh-axis，并保留人眼四向复核。双源缺图、末张截断纳入 paired-hud。只认领可验证的部分，色带检查不能证明所有场景不叠字。技能回执核验扣血和粒子创建，未证明声音可听。

~~~powershell
python -B -X utf8 -m unittest
# 使用 Lua 5.4 执行 test_motion.lua
python -B -X utf8 ship.py --guard
~~~

以下仅限获准的私桌场景，实机占用时等待。导入与构建使用新目录，已有 Native-9501 时构建拒绝覆盖。

~~~powershell
python -B -X utf8 import_b4.py --run
python -B -X utf8 ship.py --build <本次导入目录> --capture --smoke
python -B -X utf8 accept.py <本次诊断目录>
python -B -X utf8 preview.py <本次诊断目录>
python -B -X utf8 report.py <诊断目录名> <冷启目录名>
~~~

试玩使用 link.ps1 建立入口。诊断保留 2K 首次请求后的窗口帧与同序号引擎帧。预览取首轮连续 9 秒窗口序列，时间戳最近邻保帧。独立场景固定 4200，地面沿用草地。30 只附加小怪播放动画，未模拟全量 AI 或真实联机。
