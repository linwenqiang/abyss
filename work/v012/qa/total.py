"""Cross-check the output of run.py against individual raw case reports."""
from pathlib import Path
import hashlib,re
qa=Path(__file__).resolve().parent
digest=hashlib.sha256((qa.parent/'Y3-Abyss-Demo0332.zip').read_bytes()).hexdigest()
assert digest=='dca29dd7a587c26be6c575c0273cf2e834ae26feda8eab6b41facd5b2177c911'
def verify(prefix,expected):
    text=(qa/(prefix+'-summary.txt')).read_text(encoding='utf-8-sig')
    assert text.splitlines()[0]=='zip SHA256 '+digest and 'FAIL' not in text
    primary=[s for s in text.splitlines() if s.startswith('RESULT\t')]
    assert text.splitlines()[-1]==f'TOTAL {expected*29} runs, failed 0 []'
    print(text.splitlines()[0],text.splitlines()[-1])
    runs,checks,readbacks=0,0,0
    for p in sorted(qa.glob(prefix+'-*.txt')):
        if not re.fullmatch(prefix+'-(local|sync)-[0-9]+',p.stem): continue
        raw=p.read_text(encoding='utf8')
        rows=[s for s in raw.splitlines() if s.startswith('RESULT\t')]
        assert len(rows)==34 and len(set(r.split()[4] for r in rows))==34,p
        assert 'FAIL\t' not in raw and 'lua.exe:' not in raw
        assert all(s.split()[-2]==s.split()[-1] for s in rows)
        ns=sum(int(s.split()[-1]) for s in rows)
        assert raw.count('\nPASS\t')==ns
        reloads=[s for s in rows if s.split()[4] in ('restart','recover','tune_restart','tune_recover','first_restart')]
        for row in rows:
            if row not in reloads: primary.remove(row)
        rs=sum(int(s.split()[-1]) for s in reloads)
        checks+=ns
        readbacks+=rs
        runs+=len(rows)
        print(p.name,'primary',len(rows)-len(reloads),'reopen',len(reloads),'assertions',ns,'including readbacks',rs)
    assert not primary and runs==expected*34
    print('TOTAL ASSERTIONS',checks)
    print('TOTAL PRIMARY SCENARIOS ASSERTIONS',checks-readbacks)
    print('TOTAL FRESH PROCESS ASSERTIONS',readbacks)
    print('TOTAL RUNS INCLUDING FRESH PROCESS',runs)
    return runs,checks
counts=verify('release',12)
if (qa/'release-live-summary.txt').is_file():
    live=verify('release-live',2)
    print('ALL 7 RESOLUTIONS INCLUDING RECORDED 2560x1440', 'runs',counts[0]+live[0],'assertions',counts[1]+live[1])
