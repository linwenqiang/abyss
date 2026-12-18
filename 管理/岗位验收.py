import os, sys, uuid, shutil, tempfile, subprocess, re
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

SRC = Path(__file__).resolve().parents[1]
FILES = ["AGENTS.md", "work/handoff.py", "work/岗位.py", "work/handoffs/queue.json"]
def roles():
    return dict(re.findall(r"^\| \[(Y3-[^\]]+)\].*?`([a-f0-9-]{36})` \|", (tmp/"AGENTS.md").read_text(encoding="utf-8-sig"), re.M))

def run(uid,*args,ok=True,script="work/岗位.py"):
    env=dict(os.environ,CODEX_THREAD_ID=uid,PYTHONUTF8="1")
    proc=subprocess.run([sys.executable,"-B",script,*args],env=env,cwd=tmp,capture_output=True,encoding="utf-8",timeout=25)
    if ok is not None:
        assert (proc.returncode == 0) == ok,(args,uid,proc.returncode,proc.stderr[-500:],proc.stdout[-500:])
    return proc

def race(uid):
    gate.wait()
    return run(uid,"接替","开发","--原会话",old,ok=None)

if not (SRC/FILES[2]).is_file():
    sys.exit("等待岗位程序")
with tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parent) as root:
    tmp=Path(root)
    for f in FILES:
        (tmp/f).parent.mkdir(exist_ok=True,parents=True)
        shutil.copyfile(SRC/f,tmp/f)
    orig=roles()
    assert len(orig)==5
    old=orig["Y3-开发"]
    queue=tmp/FILES[-1]
    state=queue.read_bytes()
    a,b=[str(uuid.uuid4()) for _ in range(2)]
    run(a,"查看","开发")
    run(old,"核对","开发")
    run(a,"核对","开发",ok=False)
    run(orig["Y3-策划"],"接替","开发","--原会话",old,ok=False)
    run("","接替","开发","--原会话",old,ok=False)
    assert roles()==orig
    gate=Barrier(2)
    with ThreadPoolExecutor(2) as ex:
        results=list(ex.map(race,[a,b]))
    assert sum(r.returncode==0 for r in results)==1,[(r.stdout[-300:],r.stderr[-300:]) for r in results]
    winner,loser=(a,b) if results[0].returncode==0 else (b,a)
    assert roles()=={**orig,"Y3-开发":winner}
    run(winner,"核对","开发")
    run(old,"核对","开发",ok=False)
    run(old,"refresh",ok=False,script="work/handoff.py")
    run(winner,"inbox",script="work/handoff.py")
    run(loser,"接替","开发","--原会话",old,ok=False)
    before=(tmp/"AGENTS.md").read_bytes()
    run(winner,"接替","开发","--原会话",winner)
    assert before==(tmp/"AGENTS.md").read_bytes()
    assert state==queue.read_bytes()
    for role,uid in {**roles(),"Y3-项目看板":re.search(r"画板维护.*?`([a-f0-9-]{36})`",(tmp/"AGENTS.md").read_text(encoding="utf-8")).group(1)}.items():
        new=str(uuid.uuid4())
        name=role.replace("模型哥","角色与模型")+".md"
        docs=SRC/"outputs/项目协作"
        assert (docs/name).is_file() and ("看板" in role or (docs/"方法"/name).is_file())
        run(new,"接替",role,"--原会话",uid)
        run(new,"核对",role)
        run(uid,"核对",role,ok=False)
        print("PASS",role)
    assert state==queue.read_bytes()
    print("PASS: role isolation, invalid identity, race, stale owner, old write blocked, new inbox, idempotence, queue unchanged")

