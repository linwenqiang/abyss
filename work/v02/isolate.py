"""Prepare an instrumented, noninteractive copy of a verified #30 build."""
from pathlib import Path
import sys,subprocess,shutil,json,hashlib,uuid
from bundle import W, check
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def resources(root):
    result={}
    for folder in ('custom','editor_table'):
        for p in (root/folder).rglob('*'):
            if p.is_file():result[p.relative_to(root).as_posix()]=digest(p)
    return result
def fingerprint(root):
    return hashlib.sha256(json.dumps(resources(root),sort_keys=True).encode()).hexdigest()
def instrument(name,text,prefix):
    def once(s,a,b):
        assert s.count(a)==1,a
        return s.replace(a,b)
    if name=='main.lua':
        text="local qaRelease={}\n"+text
        text=once(text,"y3.game:event('鼠标-抬起', b, function(_,d)","qaRelease[b]=function(_,d)")
        text=once(text,"                click(b,item)\n            end\n        end)","                click(b,item)\n            end\n        end\n        y3.game:event('鼠标-抬起',b,qaRelease[b])")
        text=once(text,'    fitWindow(false)','    -- Keep display mode unchanged in the private copy.')
        text+='\n'+(W/'scene.lua').read_text(encoding='utf8').replace('PREFIX',prefix)
    if name=='camera_panel.lua':
        text=once(text,"bg:add_local_event('左键-按下',function()","M.press=function()")
        text=once(text,"    end)\n    bg:add_local_event('左键-抬起'", "    end\n    bg:add_local_event('左键-按下',M.press)\n    bg:add_local_event('左键-抬起'")
    if name=='wall.lua':
        text=once(text,'local ok,p=pcall(d.player.get_mouse_pos,d.player)','local ok,p=true,at(225,125)')
    if name=='camera02.lua':
        # Use private scene coordinates and suppress native edge pan on a desktop with no cursor.
        a=text.index('local function mouse()')
        b=text.index('\nend',a)
        text=text[:a]+"""local function mouse()
    if panel.sample then return table.unpack(panel.sample) end
    return .5,.5"""+text[b:]
        text=once(text,'y3.camera.set_moving_with_mouse(player,not panelDrag and not anchor and not preview and settings.edge==1 and settings.speed==0)','y3.camera.set_moving_with_mouse(player,false)')
    return text

def prepare(tag):
    assert tag.isdigit()
    original=W/'stage'/('AbyssV02_'+tag)
    root=W/'private'/('AbyssV02_'+tag)
    assert not root.exists()
    shutil.copytree(original,root,ignore=shutil.ignore_patterns('.log','*.log'))
    mp=root/'maps/EntryMap'
    sc=mp/'script'
    (sc/'.log').mkdir()
    prefix='ab30_'+uuid.uuid4().hex+'_'
    source={}
    for f in (W/'src').glob('*.lua'):
        target=sc/f.name
        assert digest(f)==digest(target)
        source[f.name]=digest(f)
        if f.name in ('main.lua','camera02.lua','camera_panel.lua','wall.lua'):
            target.write_bytes(instrument(f.name,f.read_text(encoding='utf8'),prefix).encode())
    # Preserve all assets including the 98 registered icons in section 116.
    gmp=next(mp.glob('*.gmp'))
    old,parts=check.parse(gmp.read_bytes())
    subprocess.run(['node',str(W/'pack.cjs'),str(check.LIB),str(root.relative_to(W))],check=True)
    head,new=check.parse(gmp.read_bytes())
    assert old==head and [k for k in parts if parts[k]!=new[k]]==[88]
    check.match_scripts(check.script_hashes(new[88][1]),check.inventory(root))
    stamp=fingerprint(original)
    assert fingerprint(root)==stamp
    manifest=dict(resources=stamp,prefix=prefix,source=source,gmp=digest(gmp),baseline=digest(original/gmp.relative_to(root)))
    (root.parent/(tag+'.json')).write_text(json.dumps(manifest,indent=2),encoding='utf8')
    print('verified private tree',root,prefix)
if __name__=='__main__':prepare(sys.argv[1])
