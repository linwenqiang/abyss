"""Negative controls on in-memory data and a temporary script overlay. No project writes."""
import json, subprocess,tempfile
from check import references,parse,unpack,inventory,ENTRY,SCRIPT,DEMO
from run import A,lua,probe,manifest
import art
from pathlib import Path
def reject(label,f):
    try:f()
    except (AssertionError, ValueError, KeyError) as e:
        print('DETECTED',label,str(e)[:150])
    else:raise RuntimeError('missed '+label)
def test(root):
    old,gmp,_,baseline=references()
    cur=inventory(root)
    art.verify(cur,old)
    tex=next(k for k in cur.keys()-old.keys() if k.endswith('/texture'))
    b=cur[tex]
    reject('texture payload changed',lambda:art.verify(cur|{tex:b[:-1]+bytes([b[-1]^16])},old))
    k=ENTRY+'ui/CommandHUD.json'
    d=json.loads(cur[k])
    next(x for x in d['children'] if x['name']=='hp_clip')['clip_enabled']=False
    reject('missing editor HP clipping',lambda:art.verify(cur|{k:json.dumps(d)},old))
    _,chunks=parse(cur[gmp])
    def parts(source):return {k:unpack(source[k]) for k in (10,116)}
    changed=parts(chunks)
    changed[116]['editor_icon'].remove(134280000)
    reject('missing embedded resource ID',lambda:art.sections(changed,parts(baseline)))
    changed=parts(chunks)
    hud=next(q for q in changed[10]['ui_data'] if q['name']=='CommandHUD')
    next(q for q in hud['children'] if q['name']=='portrait_clip')['visible']=True
    reject('incorrect initial portrait visibility',lambda:art.sections(changed,parts(baseline)))
    hud=manifest(root)
    for filename,was,now,needle in [
        ('main.lua','or onHud() end','end','unit/ground suppressed'),
        ('field_hud.lua','356*scale*hpFraction','356*scale','one HP, live attack'),
        ('camera02.lua','save(drag.key,drag.before)','save(drag.key,nil)','one undo restores'),
    ]:
        with tempfile.TemporaryDirectory(dir=A) as td:
            overlay=Path(td)/filename
            code=cur[SCRIPT+filename].decode()
            assert code.count(was)==1,was
            overlay.write_text(code.replace(was,now),'utf8')
            for mode in ('sync','local'):
                dest=Path(td)/mode
                dest.mkdir()
                job=subprocess.run([lua,A/'events.lua',probe,mode,overlay if filename=='main.lua' else 'main.lua',str(Path(td)/'?.lua')+';./?.lua','1920','1080','new',hud,dest],cwd=root/SCRIPT,timeout=10,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
                lines=job.stdout.decode('utf8','replace').splitlines()
                failures=[s for s in lines if s.startswith('FAIL') and needle in s]
                assert job.returncode and failures,lines[-8:]
                print('DETECTED',mode,filename,failures[0])
if __name__=='__main__':test(A/'Abyss0322')

