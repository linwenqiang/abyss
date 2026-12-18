"""Independent symbol and static UI reference check against the SDK that ships in the package."""
from pathlib import Path
from check import APPROVED,SCRIPT,ENTRY,DEMO
import json,re,sys
A=DEMO/'audit'
def manifest(project):
    paths={}
    def visit(ui,root=''):
        path=root+ui['name']
        paths[path]=ui['type']
        for child in ui.get('children',[]):
            visit(child,path+'.')
    for name in ['CommandHUD','GameHUD']:
        visit(json.loads((project/ENTRY/'ui'/(name+'.json')).read_bytes()))
    out=A/'hud.lua'
    out.write_text("return {\n"+''.join('  ['+json.dumps(k,ensure_ascii=False)+']='+str(v)+',\n' for k,v in paths.items())+'}\n',encoding='utf8')
    return out
def sdk(project,old=False):
    s=project/SCRIPT
    y=s/'y3'
    init=(y/'init.lua').read_text(encoding='utf8')
    source='\n'.join((s/name).read_text(encoding='utf8') for name in (APPROVED[:4] if old else APPROVED))
    source=re.sub(r'--.*','',source)
    subs={name:y.joinpath(*mod.split('.')).with_suffix('.lua') for name,mod in re.findall(r"y3\.(\w+)\s*=\s*require 'y3\.([^']+)'",init)}
    bodies={name:path.read_text(encoding='utf8') for name,path in subs.items() if path.is_file()}
    bodies['GameAPI']='\n'.join(path.read_text(encoding='utf8') for path in sorted((y/'meta').glob('gameapi*.lua')))
    refs=set(re.findall(r'y3\.(\w+)\.(\w+)',source))
    refs.update(('GameAPI',name) for name in re.findall(r'GameAPI\.(\w+)',source))
    failed=[]
    lines=[]
    for mod,name in sorted(refs):
        if mod in ('config','const'):continue
        body=bodies.get(mod,'')
        hit=re.search(r'(?m)^function \w+\.'+name+r'\([^)]*\)',body)
        if hit:
            lines.append(mod+' '+hit.group())
        else:failed.append(mod+'.'+name)
    aliases=set(re.findall(r':(\w+)\s*\(',source))-{'format','match','gsub','sub','find','read','close','write','event'}
    for name in sorted(aliases):
        mods=[m for m,v in bodies.items() if m!='GameAPI' and re.search(r'(?m)^function \w+:'+name+r'\(',v)]
        if not mods:failed.append(':'+name)
        else:lines.append(':'+name+' '+','.join(mods))
    (A/(project.name+'-sdk.txt')).write_text('\n'.join(lines+failed)+'\n',encoding='utf8')
    print(len(lines),'SDK names resolved, unresolved',failed)
    assert not failed
if __name__=='__main__':
    p=Path(sys.argv[1]) if len(sys.argv)>1 else DEMO/'Abyss0322'
    print(manifest(p))
    sdk(p,p.name=='Abyss02')
