"""Render the local production record from actual task spans and check artifacts."""
import json,sys,re,hashlib
from pathlib import Path
from datetime import datetime,timezone,timedelta
root=Path(__file__).resolve().parent.parent
out=root/'outputs'
def require(ok,label):
    if not ok:raise ValueError(label)
def seconds(spans):
    end=total=0
    for a,b in sorted(spans):
        require(isinstance(a,int) and isinstance(b,int) and 0<a<=b,'invalid time')
        total+=max(0,b-max(a,end))
        end=max(b,end)
    return total
def wallclock(t):
    return datetime.fromtimestamp(t,timezone(timedelta(hours=8))).strftime('%m-%d %H:%M:%S')
def duration(t):
    return '未取得' if t is None else f'{t//60} 分 {t%60:02} 秒'
def experience(d):
    """Separate usability evidence from build checks and elapsed time."""
    fields=[('route','本轮要做成的事'),('firstLook','初看画面'),('counterexample','反例和改动'),
            ('replay','同局复查'),('comparison','可比结果'),('feedback','玩家反馈与下次复查')]
    data=d.get('experience')
    if data is None:
        return ['## 玩家操作复核','','未单独记录完整操作与反例。体验以本版具体证据为准。','']
    lines=['## 玩家操作复核','']
    for key,title in fields:
        value=data.get(key)
        require(isinstance(value,str) and value.strip(),'missing experience.'+key)
        lines.append(f'- **{title}**　{value.strip()}')
    return [*lines,'']
def report(d):
    ver=d['version']
    require(re.fullmatch('[A-Za-z0-9._-]+',ver),'version')
    require((root/'AGENTS.md').is_file(),'rules missing')
    start=d['start']
    agents={i['id']:i for i in d['agents']}
    require(len(agents)==len(d['agents']),'duplicate agent')
    if d['independent']:
        require(any(i['role']=='review' and i['result'] for i in agents.values()),'missing review')
    rows=[]
    spans=[]
    for id,i in agents.items():
        runs=i['spans']
        require(runs and i['result'] and i['scope'],'missing result')
        require(all(a>=start and b and b<=d['recorded'] for a,b in runs),'unfinished or future task')
        if i['role']=='dev': spans.append(runs)
        rows.append(f"| {id} · {i['effort']} | {i['scope']} | {duration(seconds(runs))} | {i['result']} |")
    intervals=[]
    for n,runs in enumerate(spans):
        for other in spans[:n]:
            for a,b in runs:
                for c,e in other:
                    if max(a,c)<min(b,e): intervals.append((max(a,c),min(b,e)))
    overlap=seconds(intervals)
    require(overlap or d.get('serialReason'),'missing parallel evidence or dependency')
    checks=[]
    for test in d['checks']:
        raw=(root/test['file']).read_bytes()
        count=len(re.findall(test['pattern'],raw.decode('utf8','replace'),re.M))
        require(count>=test['minimum'],'check failed '+test['name'])
        checks.append('- '+test['name']+f"（{count} 条匹配）")
    require(checks,'missing tests')
    archive=out/d['archive']
    fingerprint=hashlib.sha256(archive.read_bytes()).hexdigest()
    require(fingerprint==d['sha256'],'archive mismatch')
    def delay(key):
        t=d[key]
        if t is None:return '未取得'
        require(start<=t<=d['recorded'],'bad milestone')
        return duration(t-start)
    return '\n'.join([
        '# 来自深渊 · 生产记录 '+ver,'',d['goal'],'',
        f"从 {wallclock(start)} 到 {wallclock(d['recorded'])}（北京时间）。开发负责人配置 {d['effort']}。子任务按执行记录计算，同一任务多段运行取并集。",'',
        '| 指标 | 本轮 |','|---|---|',
        '| 首个通过静态核查的工程包 | '+delay('firstBuild')+' |',
        '| 发布压缩包完成核验 | '+delay('verified')+' |',
        '| 首次实机可玩 | '+delay('playable')+' |',
        '| 至少两名开发人员同时在岗 | '+duration(overlap)+' |',
        f"| 开发负责人发起的游戏启动 / UAC / 用户确认 | {d['launches']} / {d['uac']} / {d['prompts']} |",
        '| 首轮验收 | '+d['firstPass']+' |',
        '| 返工口径与结果 | '+d['rework']+' |','',
        '| 任务与配置 | 写入范围 | 在岗时间 | 实际结果 |','|---|---|---|---|',*rows,'',
        '只统计标为 dev 的开发子任务之间的重叠，在岗时间包含等待命令的时间。不能据此直接推算节省时间。',d.get('serialReason',''),
        *experience(d),'## 原始记录复查','',*checks,'',f'[{archive.name}]({archive.name})　SHA-256 \x60{fingerprint}\x60','',
        '## 本轮结论','',d['decision'],'',d['pending'],'',d['next'],''])
if __name__=='__main__':
    d=json.loads(Path(sys.argv[1]).read_text(encoding='utf-8-sig'))
    body=report(d)
    name=out/('生产记录-'+d['version']+'.md')
    name.write_text(body,encoding='utf-8-sig')
    print(name)
