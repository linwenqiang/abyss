# 第十一稿 V4 战场切图交接

基线 main 1c53af0 · Native-8503 · 已验收 ce1a065。40 张 RGBA8 PNG，底栏 16、徽章 2、轮盘 13、头顶 9。源画为合层稿，原框与图像经 Lanczos 重采样和锐化，岩面取自 V4 空载概念，符号及遮罩按目标像素重绘。保留母版顶部、左上角色卡外观、小地图和敌方战斗特效，替换底栏、轮盘、己方条及左上生命数值。补景仅作静态演示。

## 坐标和状态

JSON 的 x/y 是 1671×941 左上坐标，矩形使用 x,y,w,h。1920×1080 的 bottom 供 set_pos 使用。按 field_hud.lua 的 s=min(1080/941,逻辑宽/1672)，底栏横坐标为逻辑宽/2+(x−835.5)×s，轮盘为逻辑宽−(1671−x)×s，底边为 (941−y−h)×s。宽屏两翼贴边，1280×720 等比缩放，窄窗按宽收缩并检查小地图避让。头顶坐标是示例，运行时由 updateBars 跟随实体投影。徽章按物品栏、头顶、轮盘分别绘制为 28、22、24。验真脚本按母版整屏缩放到 2560×1440，锚点换算会有约 1 px 差异。

actions 顺序 Q/W/R/D，建筑者启用前二，建筑启用后二。inventory 为共享两列三行。sockets 从正上顺时针，开放顺序看 v4_index，按 polygon 命中，锁瓣拦截、间隙透传。底栏仅实体区域拦截，子按钮优先。悬停金边，按下用选中层变暗，持物青边呼吸，禁用遮罩并关闭绑定。文字微软雅黑粗体 10–15，米白 #FFF0D7，青 #78FFF1，描边 #030C19。白尾在血色下方，低于 30% 加危角，进度按 UV 裁宽。九宫格为 1× 左上右下，源像素乘二，空值只等比缩放或裁切。禁止拉伸异形轮廓。

## 工程核对

参考 work/demo0322/assets.py 的结构，先核查空闲 ID，按文件主名生成 ui_images.lua 映射并以 set_image 调用。同步 texture、resource.meta、resource.repository、custom/OriginalRes/icon、editor_table/editoricon 和 resicon.json，更新 cloudresdependence.json 的 editor_icon.items 及 GMP 116 Zstd/MessagePack，保留列表尾项，按 work/v04/build.py 对照 sorted(v[:-1])。不要沿用示例固定件数或覆盖旧 ID。节点为建议，需在 layout、blocked、paint、bind 同步接入。未注册、未封包、未跑 Y3。

运行 python verify_reassemble.py 需本机母版路径、Pillow、NumPy、OpenCV 和 Windows 字体。脚本只从 JSON 和切图读取新 UI。

|相对 slices 路径|用途|1×|2×|九宫格|命中|
|---|---|---|---|---|---|
|hud/hud_bottom_frame.png|底栏岩框|878×166|1756×332|—|blocker|
|hud/portrait_builder.png|建筑者肖像|148×118|296×236|—|passthrough|
|hud/portrait_wall.png|藤木墙肖像|148×118|296×236|—|passthrough|
|hud/portrait_tower.png|射击塔肖像|148×118|296×236|—|passthrough|
|hud/slot_item_bg.png|共用槽底|101×36|202×72|[6, 6, 6, 6]|slot|
|hud/slot_hover_highlight.png|悬停|101×36|202×72|[6, 6, 6, 6]|passthrough|
|hud/slot_selected_cyan.png|选中|101×36|202×72|[6, 6, 6, 6]|passthrough|
|hud/slot_disabled_mask.png|禁用|101×36|202×72|[6, 6, 6, 6]|passthrough|
|hud/action_build_wall.png|建墙|66×64|132×128|—|button|
|hud/action_build_tower.png|建塔|66×64|132×128|—|button|
|hud/action_repair.png|维修|66×64|132×128|—|button|
|hud/action_dismantle.png|拆除|66×64|132×128|—|button|
|hud/icon_essence_purple.png|原质|24×20|48×40|—|passthrough|
|hud/icon_element_cyan.png|元素|24×20|48×40|—|passthrough|
|meme/meme_thorn_amber.png|棘甲|32×32|64×64|—|passthrough|
|meme/meme_swift_cyan.png|疾锋|32×32|64×64|—|passthrough|
|wheel/wheel_lock_icon.png|锁纹|16×18|32×36|—|passthrough|
|wheel/wheel_outer_frame.png|轮盘外框|226×220|452×440|—|passthrough|
|wheel/wheel_vortex_core.png|涡心|98×98|196×196|—|passthrough|
|wheel/wheel_energy_ring.png|能量环|98×98|196×196|—|passthrough|
|wheel/wheel_petal_01.png|正上|64×51|128×102|—|slot|
|wheel/wheel_petal_02.png|右上|64×51|128×102|—|slot|
|wheel/wheel_petal_03.png|右下|64×51|128×102|—|slot|
|wheel/wheel_petal_04.png|正下|64×51|128×102|—|slot|
|wheel/wheel_petal_05.png|左下|64×51|128×102|—|slot|
|wheel/wheel_petal_06.png|左上|64×51|128×102|—|slot|
|wheel/wheel_petal_glow_cyan.png|待装|64×51|128×102|—|passthrough|
|wheel/wheel_petal_glow_amber.png|已装棘甲|64×51|128×102|—|passthrough|
|wheel/wheel_title_plate.png|轮盘标题|211×29|422×58|—|passthrough|
|overhead/hp_danger_corner.png|危角|14×14|28×28|—|passthrough|
|overhead/icon_wrench_green.png|维修工具|16×16|32×32|—|passthrough|
|overhead/icon_hammer_red.png|拆除工具|16×16|32×32|—|passthrough|
|overhead/hp_track.png|头顶底轨|86×11|172×22|[2, 2, 2, 2]|passthrough|
|overhead/hp_fill_green.png|生命|86×11|172×22|[2, 2, 2, 2]|passthrough|
|overhead/hp_fill_red.png|濒危|86×11|172×22|[2, 2, 2, 2]|passthrough|
|overhead/hp_damage_tail.png|损尾|86×11|172×22|[2, 2, 2, 2]|passthrough|
|overhead/progress_repair_fill.png|维修进度|46×5|92×10|[2, 2, 2, 2]|passthrough|
|overhead/progress_dismantle_stripe.png|拆除进度|46×5|92×10|—|passthrough|
|hud/bar_bottom_track.png|底栏底轨|368×14|736×28|[2, 2, 2, 2]|passthrough|
|hud/bar_bottom_fill_green.png|底栏生命|368×14|736×28|[2, 2, 2, 2]|passthrough|
