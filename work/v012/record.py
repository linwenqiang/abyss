from pathlib import Path
import sys,json,time,hashlib
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w.parent))
import iteration
def read(p):
    return (w/p).read_text(encoding='utf-8-sig')
files=[]
def check(name,f,pattern,n=1):
    files.append(dict(name=name,file='work/v012/'+f,pattern=pattern,minimum=n))
check('体验初看与解包对照','ux/review.md','第 4 处箭头')
check('旧版第五局的错误结算','qa/baseline-local-2560.txt',r'LOG5.*167\s+oldHP\s+66\s+damage\s+48')
check('首包误报入口','qa/first-local-2560-markers.txt',r'MARKERS\s+model selected 2 yaw 90\s+shown\s+5')
check('首包菜单与预览提示遗漏','qa/first-local-2560-hover.txt','^FAIL',3)
check('第一修订仍误报预留入口','r2-check.txt',r'^FAIL\s+unselected fourth entrance',2)
check('复查后阻挡范围不变','edgereview/summary.txt','^PASS same blocking mask')
check('终包修正旧目标伤害','qa/release-live-local-2560.txt',r'LOG5.*167\s+oldHP\s+114\s+damage\s+0')
check('核对新目标实际伤害','qa/release-live-local-2560.txt','live second takes one 48 hit alone')
check('终包首局至下一局的完整回放','qa/release-live-local-2560.txt',r'^RESULT\s+local\s+2560\s+1440\s+first_session\s+35\s+35')
check('终包模型与方向符号两种入口显示','qa/release-live-local-2560.txt',r'MARKERS\s+(model|fallback) selected 2 yaw (90|0)\s+shown\s+2',4)
check('独立终包复测与读档','qa/release-total.txt','ALL 7 RESOLUTIONS INCLUDING RECORDED 2560x1440 runs 476 assertions 15694')
check('主会话重复技术验证','my-review.txt','TOTAL 348 runs, failed 0')
check('故障注入检出','qa/mutants.log','^DETECTED',32)
check('同起点四种墙位和五档数量','compare.log','^TRIAL ',20)
check('终包同屏入口和初值','hudtest/terminal.txt','^PASS\\s+',12)
check('窗口文字层','hudtest/width.txt','3453 visible labels, 0 overflow')
check('控制台调参回放','tunetest/result.txt','1068 checks')
check('其他区段未变、脚本嵌入一致','build.log','74 unchanged sections, section 88 matches 231')
check('连续操作核对、镜头继承与本机入口','publish.log','^PASS (14 player|camera|launcher)',3)
check('策划单部分交回','receipt-result.json','首环试玩')
check('交付队列无待接入项','final-review.json',r'"pending": \[\]')
name='Y3-Abyss-Demo0332.zip'
sha=hashlib.sha256((w/name).read_bytes()).hexdigest()
assert sha in read('qa/release-summary.txt') and sha in read('qa/release-live-summary.txt')
d=dict(start=1797543944,recorded=int(time.time()),effort='High，复盘后续接为 Ultra',agents=json.loads(read('stamp.json')),version='03.3.2',independent=True,
goal='让玩家自由准备，在同一局调时、连放两节墙、选怪、开战、切换目标，再按 R 换布局。保留玩家此前确认的镜头、操作和场景。',
archive=name,sha256=sha,firstBuild=int(read('first_build')),playable=None,verified=int(read('verified')),launches=0,uac=0,prompts=0,
firstPass='首包原有 27 组单窗口回放通过。新增独立体验复核后，入口显示与预览准星出现反例，未直接发布。',
rework='首包后两次修订。先修入口图符、悬停和计时提示，再修重叠保护区的原因提示。未改防堵距离。',
experience=dict(
route='初次进入，自主决定何时开战。边调施工时长边连续落墙，遇敌可改令，重开后无需重新选数量和工时。本次在已有首包上补做推演，下一版提前到开工时。',
firstLook='未参与开发的复核者先盲看界面合成图，找到了数量、工时和建造入口，但容易把「等 60 秒」理解成自动倒计时。改成「空格开始倒计时」。现场截图与真人寻找入口的时间尚无数据。',
counterexample='选择 2 只巨蝎时，首包画出 5 处入口，没有预览模型时只画 4 处。战斗中连放预览能右键攻击却没有准星。终版按实际数量显示，预览中指向敌人显示准星，走近施工时提示先取消。重叠入口由 Xhigh 复测发现误报，再用 Max 独立验算，448 个格心 × 5 档 × 2 个方向，禁放结果不变，提示错判从 380 次降至 0。',
replay='使用 2560×1440 离线回放，首次进图保留 F7，经 B 和 F8 把施工调至 1 秒，按 T 转向后连放两墙，木料 5 → 4 → 3。由 3 只改 2 只，空格放怪。换目标后 5 毫秒及 167 毫秒，旧目标均未扣血，新目标被打掉 48。R 后清掉墙和怪，恢复 5 木，保留 2 只、1 秒和反馈，再开一局。另测 M 走位保留菜单和战中取消退木。',
comparison='按默认键盘路径，连造五节原需五次打开列表和选墙，现只需一次。默认从按空格到刷出巨蝎的等待由 10 秒降为 0 秒，出场约 1 秒后开始追。上一版已能调至 0 秒，玩家那局仍停留在 10 秒。图标可发现性和玩家实际首次操作耗时待测。',
feedback='03.3.1 本机反馈 5 项通过、1 项未通过，口述补充了来敌和攻击问题。03.3.2 交付检查时六项待测。玩家发现的基础缺陷、重复反馈、体验倒退、问路次数及玩法意见占比尚不能比较。下次按同一问题去重，新增偏好单列。'),
decision="""[开始试玩](开始试玩-先建后战.lnk)　·　[版本清单](来自深渊-版本清单.md)　·　[开发工作方法](项目协作/方法/Y3-开发.md)

- 版本时间包括暂停和复盘间隔，不能和上版直接比快慢。上版首包用时 7 分钟，本版首包 7 分 16 秒。客户端可核对主会话与各次分工配置，均为 gpt-6.3-astra。技术复核和体验复核并行，另用独立几何算法检查重叠边界。
- 解压包核对 231 份脚本及其余 74 个区段。7 种窗口尺寸、2 条计时路径下离线复测 406 组场景和 70 次独立重读，32 类人为故障均被识别。合成图核对首屏与 F8、B 同开，已用终包数值。生产检查和模拟不能代替玩家验收。
- 固定东侧两只，回到起点后停手，用脚本运动和模拟伤害对照。无墙 6.33 秒首次受击、17.33 秒倒下。五节偏放 6.37 秒、17.37 秒。五节沿来路排列 7.09 秒、18.45 秒。排成一线截住来路 8.17 秒、19.53 秒。改变的是各节位置。单节转向仍占 3 × 3 格，未证明其独自改变绕路。时间从来敌算起，未模拟引擎挤压与攻击前摇。""",
pending='按免打扰设置未启动 Y3。手动启动时 Windows 仍可能要求授权。真实点击与悬停、怪物重叠拾取、实际阻挡与手感待试玩。正式对局节奏未改，本版不提供完工后单独拆移。',
next='等待试玩反馈。下一轮建议 High，先看 F7、口述和现场日志，确认操作是否顺手、摆墙是否改变生存机会。其余 V0.1 功能和视觉替换后置。',checks=files)
out=w.parent/'iterations/03.3.2.json'
body=iteration.report(d)
out.write_text(json.dumps(d,ensure_ascii=False,indent=2),encoding='utf8')
print('validated',len(files),'checks')

