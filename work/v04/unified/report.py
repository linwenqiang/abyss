from run import *
from ship import native,ship
rev=sys.argv[1]
folder=report/rev
gate(report)
launch=read(report/'cold/launch.json')
proof=read(native/'build.json')
assert proof['gmp']==launch['gmp']
seams=read(report/'seams.json')
video=read(folder/'video.json')
old,new=[read(report/k/'metrics.json') for k in ['control',rev]]
assert [row[:4] for row in old['nodes']]==[row[:4] for row in new['nodes']]
zones=['深渊晶窟','幽林苔石','沉渊圣殿']
sections=[]
def table(title,rows):
    sections.append('| '+' | '.join(title)+' |\n|'+'---|'*len(title)+'\n'+'\n'.join('| '+' | '.join(row)+' |' for row in rows))
    return '<table><thead><tr>'+''.join('<th>'+x+'</th>' for x in title)+'</tr></thead><tbody>'+''.join('<tr>'+''.join('<td>'+x+'</td>' for x in row)+'</tr>' for row in rows)+'</tbody></table>'
def num(x):return f'{x:+.2f}'
def values(v):return ' / '.join(map(num,v))
def pair(key,j,s):return num(old[s][key][j])+' → '+num(new[s][key][j])
rows=[]
for s,label in [('e','引擎'),('w','窗口')]:
    assert min(new[s]['foot']+new[s]['removed'])>0
    for j,z in enumerate(zones):
        rows.append([z+' · '+label,pair('rock',j,s),pair('foot',2*j,s),pair('foot',2*j+1,s),values(new[s]['removed'][j*2:j*2+2])])
visual=table(['生态 · 来源','地岩差','活木暗差','富矿暗差','采空增亮 木 / 矿'],rows)
perf=[]
for f in [report/'control',*sorted(report.glob('r[0-9]*'),key=lambda p:int(p.name[1:]))]:
    for file in sorted(f.glob('bench*.log')):
        body=file.read_text('utf8')
        hz,p95=timing(body)
        assert 'LOAD_BEGIN count=30' in body
        p99,peak=re.search(r'LOAD_END .*?p99=([\d.]+) max=([\d.]+)',body).groups()
        level='9901 对照' if f.name=='control' else ('10001' if f==folder else '试制 '+f.name)+' · '+file.stem[-1]
        perf.append([level,f'{hz:.3f}',f'{p95:.2f}',p99,peak,'达标' if passed(body) else '超限'])
assert all(row[-1]=='达标' and row[0].startswith('10001') for row in perf[-3:])
benchmark=table(['轮次','Hz','P95 ms','P99 ms','最长 ms','单轮'],perf)
seam='、'.join(f'{n} {len(seams[k])} 组最大 {max(seams[k]):.3f}' for n,k in [('实装分块','plate'),('过渡','blend'),('Basin 外沿','basin')])+'，均低于 3/255。'
assert max(max(v) for v in seams.values())<3
sessions={}
for file in report.glob('*/*.session'):
    body=file.read_text('utf8')
    assert all(t in body for t in ('-nosound','lua_abyss_silent=1','ABYSS_TEST_SILENT=1','input=internal-scene-only','PCM silent state=played','workWindows=0 empty=True closed=True'))
    sessions[file.relative_to(report).as_posix()]=sha(file)
for skill in ['design-principles','project-goals','empirical-research']:
    assert 'OK (with warnings)' in (report/(skill+'.log')).read_text('utf8')
summary=f'离线 23/23，100 种子连通。47 组缩放方差为零，常驻氛围粒子 4 组。{len(sessions)} 次归档会话均为隔离私桌，工作桌面窗口 0，进程树已回收。'
page=(here/'unified/board.html').read_text('utf8')
for k,v in dict(REV=rev,TABLE=visual,PERF=benchmark,END=summary,SEAMS=seam,GMP=proof['gmp']).items():page=page.replace('@'+k,v)
(report/'index.html').write_text(page,'utf8')
coverage=read(folder/'coverage.json')
assert coverage['frames']==video['samples']
stats=read(report/('assets-'+sys.argv[2]+'.json'))
data=dict(coverage=coverage,revision=rev,source=proof['commit'],gmp=proof['gmp'],performance=perf,assets=stats,control=old,final=new,seams=seams,sessions=sessions,videoSHA256=sha(report/'roam_unified.mp4'),video=video)
(report/'metrics.json').write_text(json.dumps(data,ensure_ascii=False,indent=2),'utf8')

md=f"""# Native-10001 · 三生态融合大世界

[打开实机对照](index.html) · [17 秒漫游](roam_unified.mp4) · [冷启记录](cold/launch.json) · [量化原始值](metrics.json) · [无头 Chrome 复核](chrome.json)

本机候选通过三轮性能红线，待三哥试玩。{summary}

- 双击 `{ship.ROOT/'outputs'/ship.SHORTCUT}`。包目录 `{native}`，40 件 WAV 均与源文件逐个比对。
- 封包源 `{proof['commit']}`，GMP SHA-256 `{proof['gmp']}`。基准 9901 独立重建为 `a1cf9bd90db9c6040d7c315d27ba5c139dc07b8e66bd6d6663cc33f70e179687`。
- 快捷方式目标为同目录 Play.cmd，游戏图标、无参数、RunAsInvoker、无提升位均核对。仅在私桌复制包运行相同 CMD，由守卫接管进程创建，日志确认版本和 READY，未在工作桌面实际双击。

## 三区与接地

±5000 内保留原随机布局、通路和碰撞。西部及营地为裂岩晶簇、青紫菌、盘根木、三叉晶矿与双柱火盆；南部为根缠层岩、绿菌垂藤、抱石树与露矿核；东部为旧金退台、尖柏、碎砖木、楔形矿及两处双层圆坛。地表为 25 块三槽精细地面和 25 块同源远景承托，近景外扩 32 像素，中心 20–28 米平滑回混。高度雾 0.049、RGB 44/73/102、Bloom 0.52，调色总控沿用原版 1.0。三盏既有灯均关闭实时阴影。

{sections[0]}

箭头为 9901 → 10001，单位为 8 位亮度级。地岩差用西、南、东固定地面和岩面 40×40 框，坐标在 metrics.json。沿用样板前向扇区，半径 57–68 减 36–46 像素，矿点按 1.42 倍且避开左侧爆囊。采空增亮比较同位内圈前后，包含模型本身的变化。晶窟木有战斗预警干扰，不能把该数字全部归于 AO。引擎再生木暗差为 {values(new['e']['regen'])}。隔离镜头 15–20 为资源，21–26 为同点吞噬采空，27–29 为活木再生。采空物不含暗片，富矿按原规则不自动再生。取消富矿整模描边以免照亮底座，保留矿物颜色、标签与小地图识别。

{seam}统计项为烘焙底色各组相邻像素绝对亮度差的均值上界，非每一个实机像素的最大差。实机 12–14 号为三段交界。首版圣殿木为 −10.49，极限镜头露蓝角，已修正根盘比例、暗片渐变及外缘 9 米延展。首轮测试曾停在旧 F8 版本号断言，增设外缘后旧顶点数断言也拦截过构建，均更新并全量重跑。试制 r5 漫游短暂露出原生草地，试制 r6 的 15 米分块仍有 29 帧露草。改为 30 米精细地表叠加 60 米远景承托，40 对重叠区三槽均逐像素一致。最终 {coverage["frames"]} 帧私桌样本按 6 像素步长筛查原生草地色，命中 {coverage["bad"]} 帧，29 个引擎静帧命中 {sum(x>0 for x in coverage["still"])} 帧。该筛查仅针对已见露底颜色与取景范围。

## 同机 30 怪 × 480 逻辑帧

{sections[1]}

同一 bench_scene.lua，计时 480 个逻辑帧间隔，排序第 456 位取 P95，逐轮判定 ≥29.8 Hz 和 ≤50.0 ms。移除重复景物载体，低频散件合并到 {stats['sectors']} 个静态分区，景物 {stats['triangles']:,} 三角面，不含角色与地表。沿用 9901 的定时器和判定顺序，合并原墙体净空计算中同一线段的重复原生坐标读取，不增加逐帧任务。10 万组与 9901 同输入的净空和距离差分结果一致，模拟坐标读取从 2,785,701 次降为 533,514 次，详见 geometry.log；这是离线调用计数，不能等同为实机耗时降幅。其他硬件或长期多人负载不在本机三轮结论内。

## 证据边界

- L0–L2 复核 [23 项结果](offline/checks.json)，三套 elemental.py check 均零错误，各有 6 条原则文档缺少适用时机的既有警告。
- L3 使用内部指令和三重静音，未变更系统音量。控制组与候选视觉场景均以固定种子 17 实拍，100 种子为离线通路检查。未逐个手玩全部科研、升阶、F8 拖动、真人联机、自然采集或长时间自由推镜。保留原建造、调试、首领与普通塔逻辑。
- 漫游为连续私桌窗口采样，H.264 无音轨、2560×1440、30 fps，510 帧使用 {video['distinctSamples']} 个独立样本。按最近时间戳取帧，无合成插帧，原始采样间隔 P95 为 {video['p95SampleMs']:.2f} ms。视频输出帧率与逻辑 Hz 分别计算。
"""
(report/'验收10001.md').write_text(md,'utf8')
print(summary,perf)