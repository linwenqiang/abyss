from run import *
rev=sys.argv[1]
p=report/rev
gate(report)
base=report.parents[1]/'Y3-Abyss-V020'
native=base/'Native-10002'
launch=read(report/'cold/launch.json')
proof=read(native/'build.json')
assets=read(report/'assets.json')
assert proof['commit']==launch['commit']
assert proof['source']=={p.name:sha(p) for p in (here/'src').glob('*.lua')}
assert all(proof['commit']==read(p/(s+'.json'))['commit'] for s in ['wide','fusion','grid','bench','high'])
assert proof['gmp']==launch['gmp']==assets['gmp']
assert len(proof['wav'])==40
for k,v in proof['wav'].items():assert sha(native/'samples'/k)==v
old,=(base/'Native-10001/AbyssV020_10001/maps/EntryMap').glob('*.gmp')
assert sha(old)=='896b96bd987bd5e64180c00ccc09b083e497110bda94a52219e118ec19802988'
for name in ['design-principles','empirical-research','project-goals']:assert 'OK' in (report/(name+'.log')).read_text('utf8')
sessions=[*(report/'r4').glob('*.session'),*p.glob('*.session'),report/'cold/10002.session',*(report/'r1').glob('*.session'),report/'r1/cold/10002.session']
for f in sessions:
    txt=f.read_text('utf8')
    assert all(k in txt for k in ('input=internal-scene-only','workWindows=0 empty=True closed=True','ABYSS_TEST_SILENT=1','-nosound','lua_abyss_silent=1','job=kill-on-close'))
assert len(sessions)>=17
seam={k:max(v) for k,v in read(report/'seams.json').items()}
assert max(seam.values())<3
lens=read(p/'lens.json')
assert len(lens)==9 and all(r[s][0]==0 for r in lens for s in 'ew')
coverage=read(p/'coverage.json')
assert not coverage['bad'] and not any(coverage['still'])
mov=read(p/'video.json')
cold=read(report/'cold/startup.json')
roi=read(report/'cold/roi.json')
world=next(i for i,r in enumerate(roi) if max(r[1:])<16)
assert min(r[0] for r in roi[world:])>=0
first2=[r for r in roi[world:] if r[0]<=roi[world][0]+2000]
assert len(first2)>30 and max(max(r[1:]) for r in first2)<16
print('first HUD samples',len(first2))
print('HUD',roi[world-1:world+2],len(roi)-world)
assert cold['first']<0 and cold['last']>=cold['ready']+2000
evidence=read(p/'metrics.json')
control=read(report/'control/metrics.json')
assert min(min(evidence[k]['foot']) for k in 'ew')>0
def table(header,rows):
    def row(tag,values):return '<tr>'+''.join(f'<{tag}>{v}</{tag}>' for v in values)+'</tr>'
    return '<table><thead>'+row('th',header)+'</thead><tbody>'+''.join(row('td',r) for r in rows)+'</tbody></table>'
rocks=[]
for i,z in enumerate(['西 · 深渊晶窟','南 · 幽林苔石','东 · 沉渊圣殿']):
    def values(d):
        q=d['e']
        return [f"{v:+.2f}" for v in [q['rock'][i],*q['foot'][2*i:2*i+2]]]
    rocks.append([z,*values(control),*values(evidence)])
tab=table(['区域','9901 地岩','活木','富矿','10002 地岩','活木','富矿'],rocks)
perf=[]
for version,desc in [("r1","60 m 调整前"),("r4","外缘试验 · 淘汰"),(rev,"80 m 候选")]:
    for name,zoom in [('bench',4200),('high',5500)]:
        for attempt,file in enumerate(sorted((report/version).glob(name+'*.log')),1):
            text=file.read_text('utf8')
            if zoom==5500:assert 'HIGH distance=5500 engine=34' in text
            else:assert re.search(r'P0SHOT 1 .* 26\n',text)
            vals,=re.findall(r'LOAD_END count=30 frames=480 hz=(\S+) p95=(\S+) p99=(\S+) max=(\S+)',text)
            perf.append([desc+f' · {attempt}',zoom,*vals,'通过' if passed(text) else '超限'])
assert len(perf)>=6
summary='，'.join(str(z)+' 通过 '+str(sum(r[-1]=='通过' for r in perf if r[0].startswith('80 m') and r[1]==z))+'/'+str(sum(r[0].startswith('80 m') and r[1]==z for r in perf))+' 轮' for z in (4200,5500))
over='、'.join(str(r[1])+' 档第 '+r[0].split(' · ')[-1]+' 轮 '+r[3]+' ms' for r in perf if r[0].startswith('80 m') and r[-1]=='超限')
verdict=summary+('。超限轮次为 '+over if over else '')
print('trials',perf)
pt=table(['版本','视距','Hz','P95 ms','P99 ms','最大 ms','单轮'],perf)
transition=f"30 m 精细地表与 80 m 远景承托。近景接缝、跨区混合、营地过渡最差分别为 {seam['plate']:.3f}、{seam['blend']:.3f}、{seam['basin']:.3f} / 255。"
intro=f"以私桌首次观测到 BOOT 为零点，0–2 秒共 {cold['n']} 帧，首个游戏画面起 2 秒另计 {len(first2)} 帧，均未见旧界面。加载期间采样有间隔，最长 {cold['maxGap']:.1f} ms。时间轴覆盖加载前后，链接打开离目标时刻最近的 2K 原帧。"
end=f"离线 23/23，47 组缩放方差为零，常驻氛围 4 组。初版在正北两上角露出草地，扩大远景后复核九个机位双源及 {coverage['frames']} 帧漫游。最终候选{verdict}。未测长局或多人表现。"
page=(here/'refined/board.html').read_text('utf8')
for k,v in dict(REV=rev,PERF=pt,TABLE=tab,COLD=intro,FRAMES=json.dumps(cold['samples']),END=end,SEAMS=transition,GMP=proof['gmp']).items():
    page=page.replace('@'+k,v)
(report/'index.html').write_text(page,'utf8')
print(rocks,perf,intro)
def markdown(headers,rows):
    return '\n'.join('| '+' | '.join(map(str,r))+' |' for r in [headers,['---']*len(headers),*rows])
md=f"""# 来自深渊 · Native-10002 高精三生态与 5500 视距

[2K 双源对照](index.html) · [15 秒跨区实录](roam_10002.mp4) · [启动记录](cold/launch.json) · [无头 Chrome](chrome.json)

**{verdict}。** 三哥可从 outputs 根目录的「开始试玩-V0.20高精三生态与5500视距10002.lnk」进入。默认 4200，滚轮与 F8 上限 5500。候选包保留 40 件 WAV 和 Play.cmd。10001 的 GMP 复核未变。

- 封包源 `{proof['commit']}`
- GMP SHA-256 `{proof['gmp']}`。扩展远景更改外部模型和贴图，GMP 与早期候选相同。资源逐项核验见包内 build.json。
- 仅本机单人隔离验真。未执行前台双击、真实外设操作、外放听感、多机同步、超宽屏、任意种子与长局穷举。

## 原版精度和三区质感

源网格保留 Veil 19,064、Dew 9,597、Fronds 20,410、Crags 14,440、Hearth 5,202 面。原生菌褶、珠点与岩体纹理 256²，边界 Rim 49,618 面、512²。按完整部件分组，278 个批次，四锚点覆盖不计作原始面数。保留风动，Bloom 0.65。六种资源沿用同一高精 AmberrootField 6,820 面轮廓，各有独立材质，原始顶点、索引、切线及 UV 还原比对一致。每个资源纹理左半为完整 1024² 岛，右半为柔边暗片，底座另加 10 面，使用原版三生态的颜色渐变接地方式。原生不透明材质在亮地上仍能看出部分外轮廓。[渐窄外缘试验](r4/contact-comparison.png) 出现点纹，三处暗差降到 −0.19、−2.33、−7.91，因此未采用。采空替换为无暗片 Spent，活木再生，矿石仍为一次性。详见 [资产核验](assets.json) 和 [生命周期读数]({rev}/metrics.json)。

{transition} 75 张近景纹理载荷与 10001 相同，40 组相邻远景的三槽重叠像素一致。首版 60 m 正北露草的 [原帧](r1/wide-e3.png) 与 [80 m 修正帧]({rev}/wide-e3.png) 保留。未收紧 ±5000。远景覆盖扩展到 80 m，使用 1024²、每米 12 个纹素。9901 复用同机种子 17 双源原图，存在战斗时差。画面观感请结合原图判断。

{markdown(['方向','9901 地岩','活木','富矿','10002 地岩','活木','富矿'],rocks)}

单位为 8 位亮度。固定 40×40 地面减岩面、邻地前向扇区减脚下，正值表示接地更暗。战斗光效与模型遮挡会影响暗差，不能单独归因于 AO。

## 开局

GameHUD 和 CommandHUD 散表与实包第 10 段默认隐藏两根和旧子件，保留 auto_create。初始化关闭预设，自定义 HUD 初绘完成后一次显根。首局 READY，HUD_COMMITTED f8=false。另行触发调试台并确认 [打开]({rev}/wide-e10.png)。

{intro} 采集从 BOOT 前 {-cold['first']:.0f} ms 到之后 {cold['last']:.0f} ms，全程 {cold['total']} 帧。头像、小地图、底栏三区域相对最终帧的平均绝对色差都低于 16 的首个样本在 {roi[world][0]} ms，前后相邻两次采样间隔为 {roi[world][0]-roi[world-1][0]:.1f} ms。窗口由 PrintWindow 采集，无法证明未采样的呈现帧。见 [时间轴](cold/startup.json)、[局部像素差](cold/roi.json)、[引擎记录](cold/engine.log)。

## 镜头与性能

焦距换算仍为 2650/4200。引擎整数接口由 26 变为 34，九处世界横跨 1000 单位投影均为 415.219 px，按实际垂直视场和 1440 高度反推眼距 {lens[0]['eye']:.2f}。中心及八向双源未见明显露底、远裁黑边或白雾遮盖，营地角色与构筑可见。未穷举单位在所有位置的裁切阈值。[九机位与角区统计]({rev}/lens.json)

{markdown(['阶段','视距','Hz','P95 ms','P99 ms','最大 ms','判定'],perf)}

每轮 30 怪 × 480 逻辑帧，独立测量。{verdict}。另列外缘试验，当时同盘有历史样本压缩工作。红线 ≥29.8 Hz 且 P95 ≤50 ms，不用均值代替单轮。P99 和最大值另列，逻辑帧不代表渲染帧。视频为 {mov['samples']} 个窗口样本中按 30 Hz 取最近帧，450 帧中来自 {mov['distinctSamples']} 个样本，无声 H.264，未合成中间画面。

## 门禁

L0–L2 [离线 23/23](offline/checks.json)，100 种子连通。L3 的 47 组缩放方差 0，常驻氛围 4 组，3 盏灯均关闭实时阴影。三套 elemental.py check 零错误，保留原则文档缺少 when 字段的警告。{len(sessions)} 次新旧候选采集均使用非活动私桌、内部输入、-nosound、测试副本原生声音关闭和 ABYSS_TEST_SILENT=1，workWindows=0，进程树已回收。入口核对同目录、游戏图标、无参、无提升位和 RunAsInvoker。以隔离副本运行同一 Play.cmd，经守卫接管启动请求，未驱动用户桌面。
"""
(report/'验收10002.md').write_text(md,'utf8')