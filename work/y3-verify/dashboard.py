"""Static, local-only review pages. Original pixels remain linked and untouched."""
import argparse
from html import escape
import json
import os
from pathlib import Path

from evidence import ROIS
from run import ROOT, RUNS, save

STYLE="""
:root{--ink:#122c31;--muted:#536970;--main:#086e62;--bad:#a4412e;--line:#cbd7d5;--paper:#f6f7f3}
*{box-sizing:border-box}
body{margin:0;color:var(--ink);background:var(--paper);font:16px/1.65 "Microsoft YaHei UI","PingFang SC",sans-serif}
main,header>div{width:min(1152px,92vw);margin:auto}
header{background:#102c30;color:#f5f6ed;padding:36px 0 32px;border-bottom:5px solid #8fc4ab}
header small{color:#9dd6bb;letter-spacing:1.2px}
header p{max-width:76ch;color:#caddd8;margin:0}
h1,h2,h3{line-height:1.36}
h1{font-size:clamp(26px,4vw,43px);margin:12px 0}
h2{margin:38px 0 12px;font-size:24px}
h3{margin:18px 0 8px}
p{margin:8px 0}
a{color:var(--main);text-underline-offset:3px}
small,.muted,figcaption{color:var(--muted);font-size:14px}
b,strong{font-weight:650}
.bad{color:var(--bad)}
.grid,.facts,.frames{display:grid;gap:15px;margin:14px 0;grid-template-columns:repeat(2,minmax(0,1fr))}
.frames{grid-template-columns:repeat(auto-fit,minmax(min(245px,100%),1fr))}
.facts{grid-template-columns:repeat(auto-fit,minmax(min(185px,100%),1fr));border-bottom:1px solid var(--line);padding:12px 0 19px}
.facts strong{display:block;font-size:27px;letter-spacing:-.65px;font-variant-numeric:tabular-nums}
figure{margin:0}
figure a{display:block}
figure svg{display:block;width:100%;height:auto;background:#e1e9e5;border-radius:4px}
figcaption{padding:7px 0 2px}
table{border-collapse:collapse;width:100%;background:white;text-align:left;font-size:14px;font-variant-numeric:tabular-nums;white-space:nowrap}
th{font-weight:600;background:#e3ece7}
td,th{padding:10px 14px;border-bottom:1px solid #dce2e0}
.wrap{overflow-x:auto;margin:12px 0}
details{border-top:1px solid var(--line);padding:14px 0}
summary{cursor:pointer;color:var(--main);font-weight:bold}
pre,code{overflow-wrap:anywhere;white-space:pre-wrap;font-family:Consolas,monospace}
nav{display:flex;gap:20px;flex-wrap:wrap;margin:18px auto}
aside{margin:20px 0;padding:14px 18px;background:#fff5dd;border-left:4px solid #b27920}
footer{margin:38px auto;border-top:1px solid var(--line);padding:12px 0 30px;font-size:14px;color:var(--muted)}
@media(max-width:660px){.grid{grid-template-columns:1fr}header{padding:26px 0}h2{font-size:21px}}
"""
NAMES={'hitbox':'第三槽边缘失效','turn':'攻击中途背向','label':'耐久字压条',
       'none':'原逻辑','passed':'已通过','review':'有待复核项','failed':'检出异常',
       'timing_only':'采集计时对照','paired':'七组双源','fast':'快速采集','legacy':'持续全屏'}
FINDINGS={'contact_overlay':'接敌时采集图标或敌方血条与构筑血条相交',
          'preview_model_unavailable':'当前客户端缺少建造预览模型接口'}


def page(output,title,intro,body):
    markup=f"""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' file:; style-src 'unsafe-inline'">
<title>{escape(title)} · 来自深渊</title><style>{STYLE}</style>
<header><div><small>来自深渊　 /　V0.11　 /　 NATIVE-9101　 /　 2560 × 1440</small>
<h1>{escape(title)}</h1><p>{escape(intro)}</p></div></header><main>{body}
<footer>本机只读证据 · 点击局部查看未标注的原始 PNG。图中的圈标由查看页叠加。窗口事件与坐标桥只能覆盖脚本交互，不能证明物理鼠标、焦点或原生 UI 遮挡。</footer>
</main></html>"""
    output.parent.mkdir(parents=True,exist_ok=True)
    output.write_text(markup,'utf8')


def table(headers,rows):
    header=''.join('<th>'+v+'</th>' for v in headers)
    body=''.join('<tr>'+''.join('<td>'+str(v)+'</td>' for v in row)+'</tr>' for row in rows)
    return f'<div class="wrap"><table><thead><tr>{header}</tr></thead><tbody>{body}</tbody></table></div>'


def facts(items):
    return '<div class="facts">'+''.join(
        f'<div><small>{escape(k)}</small><strong>{escape(str(v))}</strong></div>' for k,v in items)+'</div>'


def image(src,caption,view=(0,0,650,296),size=(650,296),marks=()):
    x,y,w,h=view
    dots=''.join(f'<circle cx="{cx}" cy="{cy}" r="8" fill="none" stroke="{color}" stroke-width="3"/>'
                 for cx,cy,color in marks)
    src=escape(src)
    text=escape(caption)
    return f"""<figure><a href="{src}" aria-label="{text}"><svg role="img" aria-label="{text}"
 viewBox="{x} {y} {w} {h}"><image href="{src}" width="{size[0]}" height="{size[1]}"/>{dots}</svg></a>
 <figcaption>{text}</figcaption></figure>"""


def tile(prefix,result,n,caption,edge=False):
    x,y,w,h=ROIS[n]
    small=result['mode']=='fast'
    marks=[(2260,1085,'#ffb665'),(2291,1085,'#55ecd8')] if edge else []
    if small:
        marks=[(cx-x,cy-y,color) for cx,cy,color in marks]
        x=y=0
    return image(prefix+f'w{n}.png',caption,(x,y,w,h),(w,h) if small else (2560,1440),marks)


def motion(prefix,row,limit=None):
    combat=row['combat']
    views=combat['window_views']
    if limit and len(views)>limit:
        reverse=[i for i,v in enumerate(views) if v['head_x']>12]
        pick=reverse[0] if reverse else len(views)//2
        views=[views[0],views[pick],views[-1]]
    return '<div class="frames">'+''.join(
        image(prefix+v['id']+'.png',
              f"{v['t']-combat['start']:+.3f} 秒　朝向 {v['yaw']:.1f}°　头部 {v['head_x']:+g} px",
              (143,100,255,175))
        for v in views)+'</div>'


def single(folder,r):
    if r['status']=='incomplete':
        page(folder/'report.html','证据不完整','本轮不能作为通过依据。',f"<aside>{escape(r['reason'])}</aside>")
        return
    t=r['timing']
    ops=r['controls']
    c=r['combat']
    inp=r['inputs']
    img=r['images']
    details=escape(json.dumps(r['failures'],ensure_ascii=False,indent=2))
    body=facts([('客户端运行',f"{t['client_s']:.2f} 秒"),('检查项',f"{r['checks']} 项"),
                ('图像写入',f"{img['image_bytes']/1e6:.1f} MB"),('可用战斗局部',f"{img['burst']} 帧")])
    body+='<nav>'+''.join(f'<a href="{n}">{s}</a>' for n,s in [
        ('result.json','判定结果'),('engine.log','引擎日志'),('input.csv','窗口事件'),('windows.csv','采图时钟'),
        ('90.session','私桌回收'),('checksums.json','证据摘要')])+'</nav>'
    if r['failures']:
        title='、'.join(NAMES.get(k,escape(k)) for k in r['failures'])
        body+=f'<h2 class="bad">{title}</h2><details><summary>查看实测值与判据</summary><pre>{details}</pre></details>'
    if r['review']:
        body+='<aside>待复核　'+'。'.join(FINDINGS[k] for k in r['review'])+'。</aside>'
    body+=f"""<h2>交互与资源变化</h2><p>{inp['keys']} 次按键，{inp['presses']} 次鼠标按下与抬起，
{inp['packets']} 次坐标传递。镜头移出 {ops['drift_cm']:.0f} 厘米，双击 F1 后检查回中。</p>
<div class="grid">{tile('',r,2,'疾锋物品悬停')}{tile('',r,3,'橙圈为首击，青圈为中心补点',True)}</div>
<p>第三槽首击后剩 {ops['edge_balance']} 木，补点后剩 {ops['after_retry']} 木。规定价格为 6 木。</p>"""
    body+=table(['资源流水','建造序号','变化','余额'],ops['ledger'])
    body+='<h2>耐久条和攻击动作</h2><div class="grid">'
    body+=tile('',r,4,'建造完成，数值与各自血条的位置')+tile('',r,6,'接敌后，核对采集徽标与耐久条位置')+'</div>'
    body+=f"""<p>第一击前摇 {c['delay_s']:.3f} 秒，耐久 {c['hp'][0]:g} → {c['hp'][1]:g}。
{c['logic_samples']} 个独立逻辑时刻，最大朝向偏差 {c['max_error_deg']:.3f}°。</p>"""
    if r['mode']=='legacy':
        body+='<aside>计时对照没有连续攻击局部，不能用于动作验收。</aside>'
    else:
        body+='<p class="muted">下方按出手时刻对齐。头部横坐标以模型投影为零点，正值在右侧。</p>'+motion('',r)
    body+='<details><summary>原始双源与局部画面</summary>'+table(
        ['序号','取景','窗口','引擎','全图平均通道差'],
        [[i,name,f'<a href="w{i}.png">查看</a>',
          f'<a href="e{i}.png">查看</a>' if (folder/f'e{i}.png').is_file() else '局部',
          img['pair_mad'].get(i,img['pair_mad'].get(str(i),'—'))]
         for i,name in enumerate(('开局','物品提示','解锁价格','两座构筑','回中','首击','重开'),1)])+'</details>'
    page(folder/'report.html',NAMES[r['mode']]+'　/　'+NAMES[r['status']],r['tag'],body)



def overview(result_file,output):
    data=json.loads(result_file.read_bytes())
    rows=data['runs']
    old=data['full_stills']
    base=rows['B']
    def src(code):
        folder=result_file.parent/rows[code]['tag']
        return Path(os.path.relpath(folder,output.parent)).as_posix()+'/'
    def stat(mode,key):
        return data['timing'][mode]['min_median_max'][key][1]
    def saved(key):
        return 100*(1-stat('fast',key)/stat('legacy',key))
    def link(code):
        return '<a href="'+src(code)+'report.html">'+code+' · '+NAMES[rows[code]['truth']]+'</a>'
    ns=len([k for k in rows if k in ('A','B','C','D')])
    npos=old['score']['tp']+old['score']['unknown_positive']+old['score']['fn']
    body=facts([('匿名全屏盲审检出',f"{old['score']['tp']} / {npos} 项"),
                ('操作与局部复核检出',f"{data['proposed']['tp']} / {npos} 项"),
                ('快速采集节省时间',f"{saved('client_s'):.1f}%"),
                ('快速采集节省写图',f"{saved('image_bytes'):.1f}%")])
    body+='<nav><a href="#turn">短暂转身</a><a href="#edge">第三槽首击</a><a href="#label">耐久字压条</a><a href="#time">时间和资源</a><a href="#runs">逐次记录</a></nav>'
    second=data['hybrid']
    body+=f"""<p>两名审查者独立查看同一批 {ns} 组实机记录，第二轮重新打乱顺序。证据不足单列，不能据此判定功能正常。</p>"""
    def line(name,r):
        s=r['score']
        return [name,r['unique_images'],f"{r['pixels']/1e6:.2f}",f"{r['seconds']:.0f}",
                s['tp'],s['tn'],s['unknown_positive']+s['unknown_negative'],s['fp']]
    body+=table(['盲审输入','图像数','百万像素','用时 / 秒','检出','确认正常','证据不足','误报'],
                [line('只看全屏',old),line('建造原图、四帧局部、事件',second)])
    body+=f"""<p class="muted">第二轮还收到 {second['note_bytes']:,} 字节原始事件。两人读图速度可能不同。上方时间与写图节省量另按客户端正常样本中位数计算。</p>
<h2 id="turn">01　命中时已经转回来了</h2>
<p>{link('D')}　看下方怪物头部，左、右、左。出手后暂时转身，单看命中后的原图无法恢复这个过程。
<a href="{src('D')}e6.png">查看击后全图</a></p>"""
    body+=motion(src('D'),rows['D'],3)
    body+='<details><summary>对照原逻辑的同一段攻击</summary>'+motion(src('B'),base,3)+'</details>'
    body+='<h2 id="edge">02　只看余额，补点会掩盖失效的边缘</h2><div class="grid">'
    body+=tile(src('C'),rows['C'],3,'首击 (2260, 1085) 标橙圈，重选后补点 (2291, 1085) 标青圈。',True)
    pairs=[]
    for code in ('B','C'):
        r=rows[code]['controls']
        pairs.append([link(code),6,r['edge_balance'],r['after_retry']])
    body+='<div><p>测试点在原始第三槽多边形内 '+str(base['controls']['margin_px'])+' px。水平错位后，边缘点击没有扣费，中心补点才解锁。</p>'
    body+=table(['样本','点击前','首击后','补点后'],pairs)
    body+='<p class="muted">余额单位为木。点击组名可追到窗口消息、同步事件回执和资源流水。</p></div></div>'
    body+='<h2 id="label">03　同一位置检查耐久数字与绿色血条</h2><div class="frames">'
    for code in ('B','A'):
        r=rows[code]
        pixels=r['hud']['labels'][0]['ink_inside']
        body+=tile(src(code),r,4,f"{code} · {NAMES[r['truth']]}，下方血条内亮字像素 {pixels}")
    body+=tile(src('B'),base,6,'原逻辑独立风险 · 紫色采集图标压住绿色血条右端')+'</div>'
    body+='<aside>保留两项复核。近战时血条与采集图标交叠，且此客户端缺少建造预览模型接口。二者不计入三种注入缺陷。</aside>'
    body+='<h2 id="time">04　相同 36 步，三种采集开销</h2>'
    body+=table(['模式','正常样本','客户端秒','场景秒','PNG / MB','存储百万像素','窗口编码毫秒'],
                [[NAMES[k],data['timing'][k]['n'],f"{stat(k,'client_s'):.2f}",f"{stat(k,'scene_s'):.2f}",
                  f"{stat(k,'image_bytes')/1e6:.2f}",f"{stat(k,'stored_pixels')/1e6:.2f}",f"{stat(k,'encode_ms'):.0f}"]
                 for k in ('legacy','paired','fast')])
    body+='<p class="muted">持续全屏按 350 毫秒轮询。七组双源每次都保留引擎和窗口的 2K 原图。快速模式保留开局、重开的两组双源，中间五个节点只保存局部。后两者都额外抓取短时战斗帧。</p>'
    body+='<h2 id="runs">05　全部计入的运行记录</h2>'
    body+=table(['样本与注入项','采集','判定','检出项','客户端秒','双源组','局部帧','回收'],
                [[link(k),NAMES[r['mode']],NAMES[r['status']],
                  '、'.join(NAMES.get(v,escape(v)) for v in r['failures']) or '—',
                  f"{r['timing']['client_s']:.2f}",r['images']['paired'],r['images']['burst'],
                  '已回收' if r['guard']['job_empty'] and r['guard']['desktop_closed'] else '待核对']
                 for k,r in rows.items()])
    data_url=Path(os.path.relpath(result_file,output.parent)).as_posix()
    body+=f'<a href="{data_url}">下载复判明细 JSON</a>'
    page(output,'Y3 实机验证对照','在同一份地图上，沿着输入、界面、状态和画面查一次操作是否生效。',body)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--data',type=Path,default=RUNS/'comparison.json')
    parser.add_argument('--out',type=Path,default=ROOT/'outputs/y3-verify-rd/index.html')
    args=parser.parse_args()
    data=json.loads(args.data.read_bytes())
    for r in data['runs'].values():
        folder=args.data.parent/r['tag']
        save(folder/'result.json',{k:v for k,v in r.items() if k not in ('code','truth','artifact_hash','script_log_hash')})
        single(folder,r)
    overview(args.data,args.out)
    print(args.out)
