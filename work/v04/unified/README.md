# V0.20 三区融合候选复核

在含授权 Y3 工具链、基线包、原地表源文件和音库的全新独立工作树执行。工作目录为 work/v04。保留现有证据，脚本拒绝覆盖同名会话和试玩入口。严禁用正式试玩入口跑自动化。

1. 使用 Windows PowerShell，设置 `$env:PYTHONUTF8='1'`、`$env:ABYSS_TEST_SILENT='1'`、`$env:ABYSS_BIOME='0'`。实机一律按项目隔离规范，只有 capture_9804 和 ship_9804 的三重静音私桌守卫可以拉起进程。遇到隔离失败立即停止。
2. `python -B unified/control.py` 从 c8be32f 还原 9901 到独立的 work/unifiedcontrol。然后 `python -B unified/run.py control`。两个工程的 9901 和 10001 都过离线检查，基准核对原 GMP。
3. `python -B fusion_assets.py 9 --terrain` 离线烘焙地表和 63 组静态模型，缺失的三套样板缓存会通过 biome.py 生成。生成的布局应与 src/fusion_layout.lua 一致。再执行 `python -B unified/edges.py edges`、`python -B unified/geometry.py`、`python -B unified/element.py`。
4. `python -B -c "from verify_9804 import offline;import fusion_assets as f;offline('10001',f.report)"`。三次执行 `python -B build.py <tag> --outputs ../../../outputs --scene <scene>`，对应 10001100 / fusion_scene.lua、10001101 / grid_scene.lua、10001102 / bench_scene.lua。构建或检查失败不得继续。
5. `python -B unified/run.py series:10001102:r10 grid:10001101:r10 fusion:10001100:r10`。三轮连续测量，不同时运行编码、构建等任务，任一超限都终止本组。版本、目录和文件后缀必须对应同一个构建。
6. 依次执行 `python -B unified/measure.py control r10`、`python -B unified/edges.py r10`、`python -B unified/video.py r10`、`python -B unified/ship.py r10`、`python -B unified/report.py r10 9`、`python -B unified/chrome.py r10`。ship 会核对原始日志和资源，再用私桌守卫冷启副本。Chrome 仅无头、本地、静音。

历史失败读数保存在验收页与 metrics.json，不用新结果覆盖。几何差分用的是旧版与当前版的实际 Lua 函数。原生草地筛查按首次露底样本色域检测，不能证明所有自由视角都没有遮挡或穿帮。