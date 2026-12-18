"""本地离线完整备份与空目录恢复，使用 ZIP64 和逐文件 SHA-256。"""
from pathlib import Path
import zipfile,hashlib,sys,json,os
from concurrent.futures import ThreadPoolExecutor
from itertools import batched
root=Path(__file__).resolve().parents[1]
def digest(f):
    with f.open('rb') as s:return hashlib.file_digest(s,'sha256').hexdigest()
def walk(base):
    with os.scandir(base) as entries:
        for e in entries:
            if e.is_symlink() or e.is_junction():continue
            if e.is_dir():
                if e.name not in ('.git','__pycache__') and not (base==root and e.name=='备份'):
                    yield from walk(Path(e.path))
            elif not e.name.endswith(('.lock','.pyc')) and e.name not in ('.env','auth.json'):
                yield Path(e.path),e.stat().st_size
def preload(pair):
    p,n=pair
    return p,p.read_bytes() if n<1048576 else None
def save(name,bases):
    dst=root/'备份'/name
    dst.mkdir(parents=True,exist_ok=False)
    rows={}
    with ThreadPoolExecutor(12) as pool,zipfile.ZipFile(dst/'data.zip','x',allowZip64=True,strict_timestamps=False) as z:
        for base,prefix in bases:
            for p,data in (pair for batch in batched(walk(base),96) for pair in pool.map(preload,batch)):
                key=(Path(prefix)/p.relative_to(base)).as_posix()
                if key in rows:raise ValueError(key)
                if data is not None:
                    z.writestr(key,data)
                    rows[key]=[len(data),hashlib.sha256(data).hexdigest()]
                    continue
                h=hashlib.sha256()
                with p.open('rb') as src,z.open(key,'w',force_zip64=True) as out:
                    while buf:=src.read(1048576):h.update(buf);out.write(buf)
                rows[key]=[z.getinfo(key).file_size,h.hexdigest()]
    (dst/'sha256.json').write_text(json.dumps(rows,ensure_ascii=False),encoding='utf8')
    print(len(rows),sum(v[0] for v in rows.values()))
def verify(dst,out=None):
    rows=json.loads((dst/'sha256.json').read_text(encoding='utf8'))
    if out:out.mkdir(parents=True,exist_ok=False)
    with zipfile.ZipFile(dst/'data.zip') as z:
        if set(z.namelist())!=set(rows) or len(z.namelist())!=len(rows):raise ValueError('文件列表异常')
        for k,(n,h) in rows.items():
            if out:
                if not (out/k).resolve().is_relative_to(out.resolve()) or ':' in k:raise ValueError(k)
                p=Path(z.extract(k,out))
                actual=digest(p)
            else:
                with z.open(k) as f:actual=hashlib.file_digest(f,'sha256').hexdigest()
            if actual!=h or n!=z.getinfo(k).file_size:raise ValueError(k)
    print('PASS',len(rows))
if __name__=='__main__':
    action,name=sys.argv[1:3]
    if Path(name).name!=name or name in ('','..','.'):raise ValueError(name)
    if action=='创建':save(name,[(root,'')])
    elif action=='恢复':verify(root/'备份'/name,Path(sys.argv[3]))
    elif action=='检查':verify(root/'备份'/name)
    else:raise ValueError(action)
