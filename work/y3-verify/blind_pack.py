"""Build anonymous evidence from paired runs. No use of fault metadata or results."""
import argparse
import json
from pathlib import Path
import re
import secrets
import shutil

from evidence import fields, load_image, require, stamp
from run import RUNS, save, sha


def copy_png(folder,src,target):
    dest=folder/target
    shutil.copyfile(src,dest)
    require(sha(dest)==sha(src),'image copy mismatch')
    return src.name


def select_evidence(folder):
    log=(folder/'engine.log').read_text('utf8')
    ticks=fields(log,'RD_TICK')
    swing,=fields(log,'RD_SWING')
    images={}
    for f in folder.glob('b???-stamp.png'):
        p,i=stamp(load_image(f,(450,15)),folder.name,True)
        if p==5 and i:
            images[i]=folder/f.name.replace('-stamp','')
    times=[float(t['t'])-float(swing['t']) for t in ticks]
    # Pick by time alone. Never choose based on facing or pixel color.
    available=sorted(images)
    selected=[]
    for wanted in (.067,.200,.333,.500):
        idx=min(available,key=lambda i:abs(times[i-1]-wanted))
        available.remove(idx)
        selected.append(idx)
    selected.sort()
    trace=[]
    for line in log.splitlines():
        m=re.search(r'\b(RD_STATE name=(?:hover3|edge3|refocusA|center3)\b|'
            r'LAB_INPUT (?:16|17|18|19) |RD_BUTTON n=(?:8|9|10) |RD_BOX shot=4 |'
            r'RD_TICK i=(?:'+'|'.join(map(str,selected))+r') |RD_SWING |HIT round=)',line)
        if m:
            trace.append(line[m.start():])
    require(len([s for s in trace if s.startswith('RD_TICK')])==4,'tick count')
    pairs={'w4.png':'w4.png',**{f'tick-{i}.png':images[i].name for i in selected}}
    return pairs,'\n'.join(trace)+'\n'


def build(mapping,out):
    out.mkdir(parents=True,exist_ok=False)
    index={}
    for code,folder in mapping.items():
        dst=out/code
        dst.mkdir()
        pairs,trace=select_evidence(folder)
        for name,original in pairs.items():
            copy_png(dst,folder/original,name)
        (dst/'trace.txt').write_text(trace,'utf8')
        index[code]=dict(tag=folder.name,images=pairs)
    return index


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('tags',nargs=4)
    p.add_argument('--out',type=Path,required=True)
    args=p.parse_args()
    values=[RUNS/tag for tag in args.tags]
    require(all(f.parent==RUNS and re.fullmatch(r'p0_[0-9a-f]{16}',f.name) for f in values),'run IDs only')
    secrets.SystemRandom().shuffle(values)
    key=build(dict(zip(('N1','N2','N3','N4'),values)),args.out)
    save(args.out.with_suffix('.json'),key)
