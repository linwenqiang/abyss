from pathlib import Path
import sys,json
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w.parent))
import handoff as h
db=h.load_db()
v=h.active_version(db)
items=h.inbox(db,h.DEV)
# Independent sandbox. Compute checks on an in-memory snapshot without moving the main release.
for stage in h.STAGES:
    row=h.scan(db,stage,v,h.DEV)
    row.update(branch='SandboxC3',inbox=[[t['id'],t['rev'],t['warning']] for t in items])
    if stage in sys.argv:
        print(row)
        with (w/'queue-checks.jsonl').open('a',encoding='utf8') as file:
            print(json.dumps(row,ensure_ascii=False),file=file)
