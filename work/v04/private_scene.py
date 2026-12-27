"""Only instrument the isolated copy. No user input or display changes."""
import hashlib
import uuid
from pathlib import Path

def instrument(files, scene, manifest):
    here=Path(__file__).resolve().parent
    assert scene.resolve() in (here/'visual.lua',here/'feedback.lua',here/'socket_scene.lua')
    prefix='ab04_'+uuid.uuid4().hex+'_'
    def replace(name,old,new):
        assert files[name].count(old.encode())==1,old
        files[name]=files[name].replace(old.encode(),new.encode())
    replace('main.lua','    fitWindow(false)','    -- Isolated viewport is owned by the private desktop runner.')
    cam=files['camera02.lua'].decode()
    start=cam.index('local function mouse()')
    replace('camera02.lua',cam[start:cam.index('\nend',start)],"""local function mouse()
    local t=now()
    if t>=20 and t<20.5 then return .994,.5 end
    if t>=20.5 and t<21 then return .006,.5 end
    if t>=22 and t<22.5 then return .994,.994 end
    if t>=23 and t<26 then return .994,.5 end
    return .5,.5""")
    replace('camera02.lua','y3.camera.set_moving_with_mouse(player,not panelInput and not panelDrag and not anchor and not preview and settings.edge==1 and settings.speed==0)','y3.camera.set_moving_with_mouse(player,false)')
    replace('wall.lua','local ok,p=pcall(d.player.get_mouse_pos,d.player)','local ok,p=true,at(325,125)')
    if scene.name=='socket_scene.lua':
        replace('field_hud.lua',"n:add_fast_event('左键-按下', function()", "local function fastPress()")
        replace('field_hud.lua','            end)\n        end\n    end\n    local function place', '''            end
            n:add_fast_event('左键-按下',fastPress)
            _G.socketClicks=_G.socketClicks or {}
            if type(key)=='string' then _G.socketClicks[key]=fastPress end
        end
    end
    local function place''')
        replace('camera02.lua','if t>=20 and t<20.5','if t>=0 then return .5,.5 end\n    if t>=20 and t<20.5')
    if scene.name=='visual.lua':
        # Drive the same local button handler, with a disposable signal in this copy only.
        replace('camera_panel.lua','return M', '''function M.privateQuit()
    local args=require 'y3.develop.arg'
    args.lua_abyss_quit=string.rep('a',32)
    activate{key='quit'}
end
return M
''')
    files['main.lua']+=b'\n'+scene.read_bytes().replace(b'PREFIX',prefix.encode())
    manifest.update(prefix=prefix,scene=scene.name,scripts={k:hashlib.sha256(v).hexdigest() for k,v in files.items()})
