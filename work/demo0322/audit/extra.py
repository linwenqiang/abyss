"""Fixtures are real Lua-produced files under a temporary audit directory."""
from pathlib import Path
import subprocess
import tempfile
import sys
from check import DEMO,SCRIPT
A=DEMO/'audit'

def exercise(cmd,hud,project):
    def launch(*params):
        job=subprocess.run(cmd+[hud,str(temp),*params],timeout=15,cwd=project/SCRIPT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        lines=job.stdout.decode('utf8','replace')
        if job.returncode: print(lines)
        job.check_returncode()
        print(lines.strip().splitlines()[-1])
        return lines

    def readback(expected,code=0):
        files={p:p.read_bytes() for p in temp.iterdir()}
        job=subprocess.run([sys.executable,'-B',str(DEMO/'report/read_feedback.py'),str(temp)],timeout=10,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        text=job.stdout.decode('utf8')
        print(text.strip())
        assert job.returncode==code and all(value in text for value in expected)
        assert files=={p:p.read_bytes() for p in temp.iterdir()},'report reader modified the source'
        return text

    with tempfile.TemporaryDirectory(dir=A) as root:
        temp=Path(root)
        cols=('missing','0','keep'),('2560','1369','keep'),('2560','1440','switch'),('2560','1440','manual'),('2563','1440','keep'),('2562','1440','switch'),('2560','1371','keep'),('2560','1372','switch'),('2560','1560','keep')
        for test in cols: launch('windows',*test)
        assert not list(temp.iterdir())
        (temp/'abyss_checklist_0321_1.txt').write_bytes(b'111111')
        readback(['尚未反馈','待测项（6）'])
        launch('mixed')
        slots=sorted(temp.glob('abyss_checklist_0322_?.txt'),key=lambda p:int(p.read_bytes().split()[1]))
        recent,older=slots[1],slots[0]
        a,b=recent.read_bytes(),older.read_bytes()
        assert a.startswith(b'ABYSS0322 8 210222\n') and b.startswith(b'ABYSS0322 7 212222\n')
        text=readback(['序号 8','未通过项（4）','待测项（1）','\n通过项（1）','view=2560x1369'])
        assert text.index('未通过项')<text.index('1. ')<text.index('4. ')<text.index('5. ')<text.index('6. ')<text.index('待测项')<text.index('3. ')<text.index('\n通过项')<text.index('2. ')
        assert all(x.decode().split(' ',2)[2] in text for i,x in enumerate(a.splitlines()[1:7]) if i not in (1,2))
        malformed=[a[:-1], a.replace(b'END 8',b'END 0'), a.replace(b'2 pan -',b'2 pan extra'),
                   a.replace(b'1 bottom ',b'1 unknown '),a.replace(b'round=',b'round=\x00'),
                   a.replace(b'round=',b'round=\xff'),a.replace(a.splitlines()[1],b'1 bottom   -  ')]
        for bad in malformed:
            recent.write_bytes(bad)
            launch('damaged')
            readback(['已忽略','序号 7','未通过项（5）','待测项（0）'])
        conflict=a.replace(b'ABYSS0322 8',b'ABYSS0322 7').replace(b'END 8',b'END 7')
        recent.write_bytes(conflict)
        readback(['冲突'],1)
        launch('conflict')
        assert recent.read_bytes()==conflict and older.read_bytes()==b
        recent.write_bytes(a[:-1])
        launch('fallback')
        readback(['序号 8','未通过项（5）','待测项（1）','\n通过项（0）'])
        older.write_bytes(b'100001')
        recent.write_bytes(a.replace(b'ABYSS0322',b'ABYSS031'))
        readback(['没有有效记录'],1)
        assert (temp/'abyss_checklist_0321_1.txt').read_bytes()==b'111111'
        print('PASS Lua -> Python report, two-slot recovery, session restart and old save isolation',cmd[3])

if __name__=='__main__':
    from run import lua,probe,manifest
    project=Path(sys.argv[1]).resolve() if len(sys.argv)>1 else DEMO/'Abyss0322'
    hud=manifest(project)
    for mode in ('local','sync'):
        exercise([lua,A/'events.lua',probe,mode,'main.lua','./?.lua','2560','1369','new'],hud,project)
