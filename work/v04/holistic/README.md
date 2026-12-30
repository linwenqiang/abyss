# 9901 整体生态样板复验

在干净独立工作树的 work/v04 目录使用 Python 3.13。沿用 Native-6612 原始工程、9704 资产、既有 Y3 2K 私桌工具与 9901 试玩启动器。原工程只读。所有 Y3 操作限授权隔离副本、私有非活动桌面与内部输入，隔离异常立即停测。不要启动前台游戏来代替采集。

1. 设置 PYTHONUTF8=1、ABYSS_TEST_SILENT=1。未设置 ABYSS_BIOME 时仍为 9901。先用 verify_9804.offline('9901',biome.OUT) 建 v0 报告，执行 python -B holistic/run.py build:tour:20700 play:tour:20700。
2. python -B holistic/prepare.py 顺序烘焙三个缓存、离线检查与探针。原始 9901 程序对模型依赖使用精确白名单，样板分支仅追加矿与残桩两个独立编号。每套使用不同的 ABYSS_BIOME=1/2/3 子进程。不得混用缓存。
3. python -B holistic/sequence.py tour grid bench1 bench2 package 按顺序采集、压测、核对资源和独立冷启。脚本使用固定探针编号，保留旧证据，重建请使用新工作树。每次进程返回异常先检查对应 .session，隔离失败不得继续实机。
4. python -B holistic/resources.py prepare 在同级 biomeprobe 复制探针依赖，登记仅限测试的新场景。再依次调用该脚本的 build 1 2 3、play 1 2 3，采空与再生场景不进入试玩。
5. 依次执行 python -B holistic/measure.py 0 1 2 3、python -B holistic/video.py 1 2 3、python -B holistic/publish.py、python -B holistic/browser.py，最后再执行 publish.py 更新证据哈希。需要 ffmpeg、ffprobe、Playwright 与本机 Chrome。所有大媒体与试玩目录留在本地。

图像测量使用未缩放的原始 2K 双源图。tour 第 1 张为营地，2、3 为预警与破绽，4–11 为八向，12–14 为活木、富矿和岩壁。近景用原图裁切。录像是独立窗口连续采样，时间戳见 private 下各 p0 目录的 living.csv。试录曾发现返程调焦覆盖镜头移动，正式三片移除该调焦。首轮矿脚整片高亮，修复后取消富矿整模描边并收窄暗片。保留原材料质和塔虚影对应关系，不新增逐帧逻辑。