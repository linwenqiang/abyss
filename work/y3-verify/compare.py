"""Recompute the study from raw local runs. No Y3 process or network access."""
import argparse
from datetime import datetime
import json
from pathlib import Path
from statistics import median

import cv2

from evidence import load_image, require
from blind_pack import select_evidence
from judge import evaluate
from run import BASE, HERE, RUNS, save, sha

TESTS = ('hitbox','label','turn')
SCENE = ('suite.lua','rd_input.lua','install.py','Window.cs','Lab.csproj')
STATS = ('client_s','scene_s','judge_s','image_bytes','stored_pixels','print_ms','encode_ms',
         'files','paired','legacy_polls','burst')


def read(p):
    return json.loads(p.read_bytes())


def score(rows):
    """Separate abstention from wrong answers, even for truly defective samples."""
    result = {k:0 for k in ('tp','fp','tn','fn','unknown_positive','unknown_negative')}
    for truth,answer in rows:
        if answer=='unknown':
            result['unknown_positive' if truth else 'unknown_negative']+=1
        elif answer=='defect':
            result['tp' if truth else 'fp']+=1
        elif answer=='clear':
            result['fn' if truth else 'tn']+=1
        else:
            raise ValueError('unknown answer')
    return result


def baseline(pair):
    """Simple full-frame RGB difference, included as a separate automated control.

    Mask only the diagnostic stripe. Measure the worst fraction of changed
    pixels (max absolute channel difference >24) among seven engine stills.
    No assertions about the deployed human/AI reviewer are inferred from this.
    """
    reference = pair['B']
    rows = {code:[] for code in pair if code!='B'}
    for i in range(1,8):
        name = f'e{i}.png'
        clean = load_image(reference/name,(2560,1440))
        for code,row in rows.items():
            image = load_image(pair[code]/name,(2560,1440))
            mask = cv2.inRange(cv2.absdiff(image,clean),(0,0,0),(24,24,24))
            mask[30:45,312:762] = 255
            row.append(mask.size-cv2.countNonZero(mask))
    return rows


def sweep(rows,mutants):
    maximum = {code:max(row) for code,row in rows.items()}
    pixels = 2560*1440-450*15
    # Include the most selective achievable 100%-recall rule on this tiny sample.
    at_all = min(maximum[key] for key in mutants)
    out = []
    for n in sorted({round(pixels*t/100) for t in (.01,.1,.25,.5,1,2,5)} | {at_all}):
        alerts = [key for key,value in maximum.items() if value>=n]
        out.append(dict(changed_pixels=n,percent=round(n*100/pixels,5),alerts=alerts,
                        tp=len(set(alerts)&mutants),fp=len(set(alerts)-mutants)))
    return dict(changes=rows,eligible_pixels=pixels,at_full_recall=at_all,thresholds=out)


def group(rows):
    summary={}
    for mode in ('legacy','paired','fast'):
        subset=[r for r in rows if r['mode']==mode and r['truth']=='none']
        require(subset, 'need a clean '+mode+' run')
        metrics={}
        for field in STATS:
            values=[r['timing'][field] if field in r['timing'] else r['images'][field] for r in subset]
            metrics[field]=[min(values),median(values),max(values)]
        summary[mode]=dict(n=len(subset),min_median_max=metrics)
    return summary


def hybrid_score(root,primary):
    second=read(HERE/'hybrid.json')
    mapping=read(root/'hybrid.json')
    raw=root/'hybrid'
    require({v['tag'] for v in mapping.values()}==set(primary),'unmatched blind populations')
    matrix=[]
    images=pixels=payload=notes=0
    for code,answer in second['answers'].items():
        row=mapping[code]
        tag=row['tag']
        for test in TESTS:
            matrix.append((primary[tag]==test,answer[test]))
        note=raw/code/'trace.txt'
        notes+=note.stat().st_size
        expected,trace=select_evidence(root/tag)
        require(trace==note.read_text('utf8') and row['images']==expected,'wrong hybrid frame list or trace')
        require({p.name for p in (raw/code).iterdir()}==set(expected)|{'trace.txt'},'unexpected blind material')
        for name,original in row['images'].items():
            file=raw/code/name
            require(sha(file)==sha(root/tag/original),'hybrid PNG mismatch')
            images+=1
            pixels+=2560*1440 if original=='w4.png' else 650*296
            payload+=file.stat().st_size
    require(images==second['unique_images'],'missing hybrid images')
    seconds=(datetime.fromisoformat(second['ended_cst'])-datetime.fromisoformat(second['started_cst'])).total_seconds()
    return dict(seconds=seconds,unique_images=images,image_bytes=payload,note_bytes=notes,pixels=pixels,
                score=score(matrix),source=mapping)


def compare(plan,root):
    blind=read(HERE/'blind.json')
    seen=set()
    identity=None
    evaluated={}
    labelled=plan['samples']
    for code,sample in labelled.items():
        tag,mode,truth=sample
        require(tag not in seen and Path(tag).name==tag,'duplicated or invalid sample')
        seen.add(tag)
        folder=root/tag
        result=evaluate(folder)
        meta=read(folder/'manifest.json')
        require((mode,truth)==(meta['capture'],meta['fault']),'experiment key changed')
        require(truth in (*TESTS,'none'),'unsupported fault')
        current={k:meta['tools'][k] for k in SCENE}
        if identity is None:
            identity=current
        require(identity==current,'route, instrumentation or driver changed')
        result.update(code=code,truth=truth,
                      artifact_hash=sha(folder/'checksums.json'),
                      script_log_hash=sha(folder/'engine.log'))
        evaluated[code]=result
    matrix=[]
    technique=[]
    retest=[]
    stills=payload=0
    for code,answer in blind['answers'].items():
        r=evaluated[code]
        require(r['mode']=='paired','blind source needs all seven pairs')
        for test in TESTS:
            truth=test==r['truth']
            matrix.append((truth,answer[test]))
            technique.append((truth,'defect' if test in r['failures'] else 'clear'))
        for shot in range(1,8):
            original=root/r['tag']/f'e{shot}.png'
            require(sha(original)==sha(root/'blind'/code/original.name),'blind source mismatch')
            stills+=1
            payload+=original.stat().st_size
    require(stills==blind['unique_images'],'missing blind image')
    for code,r in evaluated.items():
        if code not in blind['answers'] and r['mode']!='legacy':
            for test in TESTS:
                retest.append((test==r['truth'],'defect' if test in r['failures'] else 'clear'))
    paired={k:root/r['tag'] for k,r in evaluated.items() if r['mode']=='paired'}
    mutated={k for k in paired if evaluated[k]['truth']!='none'}
    diff=sweep(baseline(paired),mutated)
    seconds=(datetime.fromisoformat(blind['ended_cst'])-datetime.fromisoformat(blind['started_cst'])).total_seconds()
    metrics=group(evaluated.values())
    hybrid=hybrid_score(root,{evaluated[k]['tag']:evaluated[k]['truth'] for k in blind['answers']})
    return dict(reference=BASE,scene=identity,
                full_stills=dict(seconds=seconds,unique_images=stills,image_bytes=payload,
                                 pixels=stills*2560*1440,score=score(matrix)),
                hybrid=hybrid,proposed=score(technique),additional_runs=score(retest),full_diff=diff,
                timing=metrics,runs=evaluated)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cases',type=Path,default=HERE/'cases.json')
    parser.add_argument('--root',type=Path,default=RUNS)
    parser.add_argument('--out',type=Path,default=RUNS/'comparison.json')
    a=parser.parse_args()
    data=compare(read(a.cases),a.root)
    save(a.out,data)
    print(json.dumps({k:v for k,v in data.items() if k not in ('runs','scene')},indent=2))
    mismatches={k:list(r['failures']) for k,r in data['runs'].items()
                if set(r['failures'])!=({r['truth']} if r['truth']!='none' else set())}
    if mismatches:
        raise SystemExit('Unexpected regression: '+str(mismatches))


if __name__=='__main__':
    main()
