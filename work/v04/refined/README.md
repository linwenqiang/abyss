# Native-10002 独立候选复核

在具备本项目 Windows 工具链、原始高精网格、音库、10001 地表缓存与 9901 同机证据的独立工作树执行。工作目录为 work/v04，设置 PYTHONUTF8=1、ABYSS_TEST_SILENT=1、ABYSS_BIOME=0。禁止直接调用 Play.cmd 做自动测试。实机仅用项目的三重静音私桌守卫，隔离失败即停。保留历史样本，不覆盖已发布的候选包或入口。

1. 只读复用 private/fusion/Plate* 三槽纹理和 outputs/V0.20/验真/10001/control。执行 python -B polished.py 和 python -B refined/run.py baseline，再核对布局与封包源。原始网格来自本机 Abyss_4200 和 AmberrootField 资产。
2. 用 python -B -c "from verify_9804 import offline;import polished as f;offline('10002',f.report)" 跑门禁。运行 python -B refined/element.py。所有构建固定同一源提交。依次用 python -B build.py 1000230 --outputs ../../../outputs --scene wide_scene.lua 创建探针，其余 1000231 至 1000234 依次对应 fusion、grid、bench、high。
3. python -B refined/ship.py r3 --stage 和 python -B refined/verify_assets.py private/native10002_r3 核对原始数据与打包 HUD。在无其他负载时运行 python -B refined/run.py r3:wide:1000230 r3:fusion:1000231 r3:grid:1000232 r3:bench:1000233 r3:high:1000234。
4. 用 python -B refined/edges.py edges r3 检查边界和漫游。分别执行 refined/lens.py r3、refined/measure.py r3 control 和 refined/video.py r3。目检正北角、九机位双源、采空前后和对照原图。报告保留 r1 远景扩展前和 r4 渐窄暗片试验的失败样本及性能。
5. 执行 python -B refined/ship.py r3，核对入口与守卫私桌启动，运行 python -B refined/filmstrip.py。逐帧审查 cold/strip*.jpg 和同名目录原图，核对 roi.json、states.csv、engine.log 后才可填写零闪现结论。最后运行 python -B refined/report.py r3 与 python -B refined/chrome.py r3。大文件只保留在本地 outputs。