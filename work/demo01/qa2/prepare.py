from pathlib import Path
import hashlib,shutil
qa=Path(__file__).resolve().parent
w=qa.parent
assert not (qa/'session.log').exists()
src=w/'Abyss01'
def manifest(p):
    return ''.join(hashlib.sha256(f.read_bytes()).hexdigest().upper()+' '+str(f.relative_to(p))+'\n' for f in sorted(p.rglob('*')) if f.is_file())
shutil.copytree(src,w/'RetryCold',dirs_exist_ok=True)
for name in ('RetryCold','RetryProbe'):
    t=w/name
    m=manifest(t)
    assert len(m.splitlines())==705 and not any((t/'maps/EntryMap/script/.log').iterdir())
    if name=='RetryCold':assert m==manifest(src)
    else:
        assert (t/'maps/EntryMap/script/main.lua').read_bytes()==(src/'maps/EntryMap/script/main.lua').read_bytes()+b'\n'+(w/'qa/run.lua').read_bytes()
    (qa/(name+'.hash')).write_text(m,encoding='utf8')
s=(w.parent/'duel/qa/Fixed.cs').read_text(encoding='utf8').replace('Duel01','Abyss01').replace('Y3Duel_','Y3Abyss_').replace('Y3 Duel','Y3 Abyss').replace(r'\work\duel"',r'\work\demo01"')
assert str(w) in s
s=s[:s.index('      if(action=="ground"){')]+'      {\n'+s[s.index('        int v=action=='):]
s=s[:s.index('     if(action==0&&')]+'''     if(action==0&&t>1500){TestEvent(d,pi.pid,"space");action++;}
     else if(action==1&&(data.Contains("[Abyss01] END round=1 ")||t>18000)){
        TestEvent(d,pi.pid,"reset");action++;
        stop=Math.Min(stop,sw.ElapsedMilliseconds+2900);
     }
'''+s[s.index('    }\n    if(data.Contains("[Abyss01] QA_ERROR"'):]
s=s.replace('2500:15500','2500:23000')
s=s.replace('   if(file!="") using','''   if(!probe)done=done&&action==2&&Read(file).Contains("[Abyss01] READY round=2 ");
   if(file!="") using''')
(qa/'Fixed.cs').write_text(s,encoding='utf8')

s=s.replace('ColdTest','RetryCold').replace('PlayTest','RetryProbe').replace('Y3Abyss_','Y3Field_').replace('\\qa\\','\\qa2\\').replace('\\qa"','\\qa2"')
assert r'\qa2\session.log' in s and 'RetryProbe' in s
(qa/'Fixed.cs').write_text(s,encoding='utf8')
