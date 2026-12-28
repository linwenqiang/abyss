"""Create a small export with checksums and raw excerpts, never game data or full logs."""
from importlib.metadata import version
import hashlib
import json
import platform
import re
import subprocess

from cleanup_check import check as cleanup
from compare import read
from evidence import require
from run import HERE, RUNS, VISION, check, save, sha

PILOTS={
    'p0_acf938346f8b4ce3':'additional desktop lookup rejected the first target before any input',
    'p0_e7857c602b114237':'raw message feasibility probe',
    'p0_71a26338fcb148e9':'widget coordinates and UI callbacks',
    'p0_337850a8dab54f1c':'35-action pilot, missing e2',
    'p0_027687b278e248a7':'35-action pilot, adjusted engine capture spacing',
}


def concise(value,depth=0):
    """Keep short arrays and objects on one line so individual runs are easy to diff."""
    plain=json.dumps(value,ensure_ascii=False)
    if len(plain)<154 or not isinstance(value,(dict,list)):
        return plain
    if isinstance(value,list):
        start,stop,rows='[',']',[concise(v,depth+1) for v in value]
    else:
        start,stop='{','}'
        rows=[json.dumps(k,ensure_ascii=False)+': '+concise(v,depth+1) for k,v in value.items()]
    indent='\n'+'  '*depth
    return start+indent+'  '+(','+indent+'  ').join(rows)+indent+stop


def excerpts(folder):
    log=(folder/'engine.log').read_text('utf8')
    pattern=re.compile(r'(?:RD_STATE name=(?:initial|equipX|removeX|builtA|builtB|hover3|edge3|center3|denied4|'
                       r'chooseEnemy|strike|reset) |RD_BOX shot=4 kind=text |RD_SWING |HIT round=|RD_END |'
                       r'RD_COMMAND |LAB_KEY |LAB_MOUSE |LAB_RAW |LAB_POS 5\.100 |ISOLATED_COMPLETE )')
    selected=[]
    for line in log.splitlines():
        m=pattern.search(line)
        if m:
            selected.append(line[m.start():])
    return dict(engine_log_sha256=sha(folder/'engine.log'),events=selected)


def package():
    target=HERE/'evidence'
    target.mkdir(exist_ok=True)
    study=read(RUNS/'comparison.json')
    raw={}
    for code,r in study['runs'].items():
        p=RUNS/r['tag']
        require(sha(p/'checksums.json')==r['artifact_hash'] and sha(p/'engine.log')==r['script_log_hash'],
                'evidence set changed since evaluation')
        if code in ('A','B','C','D'):
            raw[code]=excerpts(p)
    for tag,description in PILOTS.items():
        folder=RUNS/tag
        raw[tag]=dict(note=description,session=(folder/'90.session').read_text('utf8').splitlines(),
                      frames=sorted(f.name for f in folder.glob('e*.png')),**excerpts(folder))
    offline=read(RUNS/'offline.json')
    for name,v in offline.items():
        require(v['returncode']==0,'offline failure '+name)
        v['log_sha256']=sha(RUNS/(name+'.log'))
    env=dict(python=platform.python_version(),
             node=subprocess.check_output(['node','--version'],text=True).strip(),
             dotnet=subprocess.check_output(['dotnet','--version'],text=True).strip(),
             packages={p:version(p) for p in ['opencv-python','numpy','Pillow','msgpack','zstandard']},
             packer=sha(VISION/'pack.cjs'),library=sha(check.LIB),
             adjudication_lf_sha256={name:hashlib.sha256((HERE/name).read_text('utf8').encode()).hexdigest()
                                     for name in ('judge.py','evidence.py','compare.py')})
    audit=cleanup()
    compact=concise(study)
    require(json.loads(compact)==study,'snapshot serialization')
    (target/'summary.json').write_text(compact+'\n','utf8')
    save(target/'receipts.json',raw)
    save(target/'checks.json',dict(offline=offline,environment=env,cleanup=audit))
    print('Exported',len(study['runs']),'real study runs and',len(PILOTS),'pilot records')
    print(json.dumps({k:v for k,v in audit.items() if k!='tags'}))


if __name__=='__main__':
    package()
