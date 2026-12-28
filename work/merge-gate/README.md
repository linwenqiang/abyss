# Native 合入前核验

从当前工作树根运行，需 Python 3.13 和 Git。默认只读，无 Y3、无封包、无合并。包与主仓可以分开查，也可在同一命令传入。成功返回 0，发现不符返回 1，参数错误返回 2。

## 封包时保留原件

首次试玩前在运行目录外留一份可信 Native 原包，包含 build.json、启动文件和工程目录。不要拿试玩后的候选给自己作证。最少单独保存可信 build.json 与同次封包的 custom/CustomImportRepo.local/resource.repository。以下路径替换成相应版本。

~~~powershell
$gate = 'work/merge-gate/verify_release_gate.py'
$native = '../outputs/V0.12/Y3-Abyss-V012/Native-9201'
$original = 'D:/archive/Native-9201'
python -B -X utf8 $gate --candidate $native --reference $original --repo ..
# 只有索引时
python -B -X utf8 $gate --candidate $native --reference "$original/build.json" --original-xml "$original/AbyssV012_9201/custom/CustomImportRepo.local/resource.repository"
~~~

- **FULL_PASS** 逐文件比较原包，包含启动脚本、build.json、唯一 EntryMap GMP、Lua 和未入索引的资产。除下述 XML 外均要求 SHA-256 一致。缺失、额外非白名单文件、链接、索引与原件冲突均拦截。
- **INDEX_ONLY_PASS** 只保证 build.json 字节及其 gmp、source、monsters、textures 指向的文件。输出未覆盖数量，不能作为整包一致的证明。原 XML 摘要未变可省略 --original-xml。若已变化，必须提供与索引 SHA-256 匹配的原 XML，单凭摘要无法推断原字段。
- **XML_SEMANTIC_EQUAL** 只用于上述唯一路径。比较完整元素树、GUID、重复项数量、属性和嵌套字段值，忽略缩进、属性顺序、条目及具名字段的排列。重复 GUID、条目增删、字段或容器变更均失败。原件也须可解析。
- **RUNTIME** 逐个打印试玩新增文件。只允许工程 maps/EntryMap/script/ 下的 abyss_v04_camera_正整数.json 和 .log/ 下的 abyss_exit.log、gctrace.log、lua_player数字_test_account数字.log。原包已有文件仍逐字节核对。此名单用于识别试玩痕迹，正式分发使用干净原件。

## 主仓状态

~~~powershell
python -B -X utf8 work/merge-gate/verify_release_gate.py --repo ..
# 确认 REGISTERED 列表后按输出命令执行
python -B -X utf8 work/merge-gate/verify_release_gate.py --repo .. --apply-exclude
~~~

将 .. 换成生产主仓根目录。只认同时出现在 Git 未跟踪状态和 worktree list --porcelain 中、根路径和 Git 公共目录复核一致的工作树。仅这些目录可在干跑时通过。其他改动逐条报 DIRTY 并返回非零。显式应用只追加根锚定的精确目录规则到公共 .git/info/exclude，保留原内容并重查；不会删除目录或改动 Git 索引。路径含通配符时拒写。工作树移除后若要复用同名普通目录，人工复核旧规则。

离线回归用 python -B -X utf8 -m unittest discover -s work/merge-gate。测试只在临时目录造包和写入临时仓库的排除规则。合入核验不代替 [L3 操作与视觉验收](../y3-verify/README.md)。
