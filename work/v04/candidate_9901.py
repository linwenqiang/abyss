"""Run offline + guarded bench for the single-feature trial before ship_9804.py --tag 9901 package."""
from private_run import captures
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

from gate_9804 import inputs, sha, verify_run
from verify_9804 import HERE, ROOT, offline, source

documents = ('PRINCIPLES.md','GOALS.md','docs/research/2026-12-29-visual-hitfeel-monster-ui.md')
report = ROOT/'outputs/V0.19/验真/9901'


def gate(path):
    assert __debug__ and path == report
    subprocess.run(['git','diff','--exit-code','6014a8c4b21ebd632ac3b07a854df98ad6a10804',
                    '--','src',':!src/release_notes.lua'],cwd=HERE,check=True)
    checks=json.loads((path/'offline/checks.json').read_bytes())
    assert len(checks)==23 and not any(checks.values())
    assert inputs()==json.loads((path/'offline/inputs.json').read_bytes())
    verify_run(path,'bench',1)
    proof=json.loads((path/'bench.json').read_bytes())
    assert proof['commit']==subprocess.check_output(['git','rev-parse','HEAD'],cwd=HERE,text=True).strip()
    assert proof['release']=='9901' and proof['scene']=='bench_scene.lua'
    assert proof['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
    log=(path/'bench.log').read_text('utf8')
    match=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',log)
    print(match[0])
    assert float(match[1])>=29.8 and float(match[2])<=50.0


if __name__=='__main__':
    assert __debug__
    os.environ.update(PYTHONUTF8='1',PYTHONIOENCODING='utf-8',ABYSS_TEST_SILENT='1')
    offline('9901',report)
    tag=sys.argv[1]
    subprocess.run([sys.executable,'-B','build.py',tag,'--outputs',source,'--scene','bench_scene.lua'],cwd=HERE,check=True)
    subprocess.run([sys.executable,'-B','capture_9804.py',tag],cwd=HERE,check=True)
    manifest=(HERE/'private'/f'{tag}.json').read_bytes()
    proof,=[p for p in captures('p0_*/proof.json') if json.loads(p.read_bytes())==json.loads(manifest)]
    for name,dest in [('proof.json','bench.json'),('90.session','bench.session'),('window.csv','bench-window.csv'),
                      ('e1.png','bench-e1.png'),('w1.png','bench-w1.png'),
                      ('AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log','bench.log')]:
        shutil.copyfile(proof.parent/name,report/dest)
    gate(report)
