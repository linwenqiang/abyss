"""从生产账本和独立决定生成成果索引。不回写审批。"""
import sys,json,re,hashlib
from pathlib import Path
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'work'))
import handoff as h
import 看板

def build():
    db=h.load_db()
    notes=h.read(root/'管理/决定.json')
    out=[]
    def add(key,title,cat,design,tech,keep,todo,src,files):
        files=list(dict.fromkeys(files))
        for f in files:
            if not (root/f).resolve().is_relative_to(root) or not (root/f).is_file():raise ValueError(f)
        if not files or any(x['id']==key for x in out):raise ValueError(key)
        out.append(dict(id=key,title=title,category=cat,design=design,technical=tech,inherit=keep,next=todo,source=src,files=files))
    release=root/'outputs/来自深渊-版本清单.md'
    manifest=release.read_text(encoding='utf-8-sig')
    current=re.search(r'生产记录-([\d.]+)\.md',manifest)[1]
    pkg=re.search(r'\(([^()]+\.zip)\)',manifest)[1]
    add('current','试玩版 '+current,'开发','已发布','实机结论按 F7 分项记录','按版本清单复现当前操作，保留同版反馈。','核对玩家反馈和生产记录中的未验项。','版本清单与同版生产记录',['outputs/来自深渊-版本总览.png','outputs/来自深渊-版本清单.md','outputs/生产记录-'+current+'.md','outputs/'+pkg])
    if current=='03.3.2':
        add('dev-0333','03.3.3 在研','开发','开工记录','未发布','以 03.3.2 为可恢复基线，保留本轮源码。','核实本轮目标与暂停范围，不能用开工编号替换发布版。','开发开工扫描及现有源文件',['work/v013/start.json','work/v012/build.py','work/v012/publish.py'])
    for key,item in db['items'].items():
        files=list(item['draft'])
        approved=item.get('approval') or {}
        title=item['title']
        d='确认采用' if approved and item.get('scope')=='正式接入' else ('已确认 · '+item.get('scope','') if approved else '候选')
        tech=item['state']+(' · '+item['version'] if item.get('version') else '')
        keep=approved.get('note') or item['note']
        todo=item['note'] if approved else '保留原稿，按用户决定更新采用范围。'
        src='交付记录 '+key+' · '+str(approved.get('turn') or item.get('draft_turn') or item['rev'])
        meta=notes.get(key,{})
        match=meta.get('draft') in item['draft'].values()
        if match and not approved:
            title,d,tech,keep,todo,src=[meta.get(k,v) for k,v in zip(('title','design','technical','inherit','next','source'),(title,d,tech,keep,todo,src))]
        if h.drift(item):
            d='原件有变化，待核对'
            todo='核对文件摘要和原决定，暂停引用。'
        add(key,title,h.display_role(item['owner'])[3:],d,tech,keep,todo,src,files)
        for entry in item['history']:
            if entry['action']=='送审' and entry.get('draft') and entry['draft']!=item['draft']:
                valid=[f for f in entry['draft'] if (root/f).is_file()]
                if valid:add(key+'-r'+str(entry['rev']),entry['title']+' · r'+str(entry['rev']),'历史稿件','历史归档','保留原记录',entry.get('note','原稿对照'),'仅供追溯，详见 '+key,entry['at'],valid)
    for p in sorted((root/'outputs').glob('Y3-*.zip')):
        if p.stem=='Y3-Abyss-SandboxC':
            add('sandbox-c','生存沙盒 C','开发','独立试玩','未合并主版','保留独立采集、建造与来敌试验。','用同样的预算和来敌比较塔位。','独立包内说明与构建脚本',['outputs/生存沙盒C-试玩清单.md','outputs/Y3-Abyss-SandboxC/先看这里.txt','outputs/Y3-Abyss-SandboxC.zip','work/sboxC/bundle.py'])
            continue
        if p.name!=pkg:add(p.stem,p.stem,'历史试玩','历史归档','独立包','保留当时的运行内容。','仅在隔离目录解包复查。','发布目录',[p.relative_to(root).as_posix()])
    for n,p in enumerate(sorted((root/'历史/会话资料').glob('*/outputs'))):
        files=[f.relative_to(root).as_posix() for f in sorted(p.glob('*')) if f.is_file() and f.suffix.lower() in ('.md','.html','.png','.pdf')]
        if files:add('ref-'+str(n),p.parent.name,'历史资料','参考归档','未导入当前版','留存历史上下文。','引用前核对当前决定。','历史/会话资料/来源与校验.csv',files)
    for p in sorted((root/'管理/补充').glob('*.json')):
        row=h.read(p)
        add(*(row[k] for k in ('id','title','category','design','technical','inherit','next','source','files')))
    h.atomic(root/'管理/成果.json',json.dumps(out,ensure_ascii=False,indent=2)+'\n')
    return 看板.build()

if __name__=='__main__':
    with h.queue_lock():print(build())
