"""检查迁移前后的内容差异，生成可按路径或哈希查询的清单。"""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import hashlib,json,os,csv,collections,sys
root=Path(__file__).resolve().parents[1]
dest=root/'管理/核验'
src=Path('F:/gpt/2026-12-17/thread-01a283fb-566b-7e30-a088-31ddb08c4723')
early=root.parent/'来自深渊2'
def calc(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def check(pair):
    key,p=pair
    source=src/key
    if key.startswith('历史/早期工程/'):
        source=early/key.split('/',2)[2].replace('原议题/','.workbuddy/issues/')
    elif key.startswith('历史/'):source=None
    sha=calc(p)
    old=calc(source) if source and source.is_file() else ''
    state=('相同' if old==sha else '变更') if old else '新增或另表'
    return [key,p.stat().st_size,sha,state,str(source or ''),old]
def paths():
    for rel in ['outputs','work','历史']:
        for base,dirs,files in os.walk(root/rel):
            for n in files:
                p=Path(base)/n
                yield p.relative_to(root).as_posix(),p
    yield 'AGENTS.md',root/'AGENTS.md'
if __name__=='__main__':
    with ThreadPoolExecutor(12) as pool:rows=list(pool.map(check,paths()))
    seen={r[0] for r in rows}
    missing=[]
    for base,prefix in [(src,''),(early,'历史/早期工程/'),(early/'.workbuddy/issues','历史/早期工程/原议题/')]:
        for d,dirs,files in os.walk(base):
            if base==early:dirs[:]=[x for x in dirs if x not in ('.git','.codex')]
            if Path(d)==early:dirs[:]=[x for x in dirs if x not in ('.cache','.codex','.workbuddy','.git')]
            for n in files:
                key=prefix+(Path(d)/n).relative_to(base).as_posix()
                if key not in seen:missing.append(key)
    counts=collections.Counter(r[2] for r in rows)
    for file,subset in [('迁移清单',rows),('变更',[r for r in rows if r[3]=='变更']),('重复内容',sorted([r for r in rows if counts[r[2]]>1],key=lambda r:r[2]))]:
        with (dest/(file+'.csv')).open('w',encoding='utf-8-sig',newline='') as f:
            w=csv.writer(f);w.writerow(['现位置','字节','SHA256','核验','原位置','原SHA256']);w.writerows(subset)
    summary=dict(files=len(rows),bytes=sum(r[1] for r in rows),states=collections.Counter(r[3] for r in rows),duplicates=sum(n>1 for n in counts.values()),missing=missing)
    (dest/'盘点.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf8')
    print(str(summary)[:600])
    if missing:sys.exit(1)
