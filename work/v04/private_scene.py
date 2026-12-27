"""Only instrument the isolated copy. No user input or display changes."""
import hashlib
import uuid
from pathlib import Path

def instrument(files, scene, manifest, queue=False):
    here=Path(__file__).resolve().parent
    assert scene.resolve() in (here/'loop_scene.lua',here/'world_scene.lua',here/'interaction_scene.lua',here/'visual.lua',here/'feedback.lua',here/'socket_scene.lua',here/'native_probe.lua',here/'siege_probe.lua')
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
    if scene.name=='interaction_scene.lua':
        replace('wall.lua','local ok,p=true,at(325,125)',"local ok,p=true,require('battle_layout').world")
        replace('main.lua','local ok, pt = pcall(player.get_mouse_pos, player)',"local ok, pt=true,require('battle_layout').world")
        replace('field_hud.lua','local function cursor()', '''local function cursor()
        local p=require('battle_layout').world
        if p then
            local x,y=y3.game.world_pos_to_camera_pos(p)
            return x/y3.ui.get_window_width(),y/y3.ui.get_window_height()
        end
        if not p then return .5,.5 end''')
    if scene.name in ('socket_scene.lua','native_probe.lua','siege_probe.lua','world_scene.lua','interaction_scene.lua'):
        replace('camera02.lua','if t>=20 and t<20.5','if t>=0 then return .5,.5 end\n    if t>=20 and t<20.5')
    if scene.name=='loop_scene.lua':
        replace('field_hud.lua','local function cursor()', '''local function cursor()
        local p=require('battle_layout').probe
        if p then return p[1],p[2] end''')
        replace('camera02.lua','if t>=20 and t<20.5', '''if t>=29 and t<29.21 then return .994,.5 end
    if t>=0 then return .5,.5 end
    if t>=20 and t<20.5''')
    if scene.name in ('loop_scene.lua','world_scene.lua'):
        replace('main.lua','        enemies[#enemies+1]=u', '''        trace('WATCH_POINT actor=%d',u:get_id())
        local turn=u.set_facing
        u.set_facing=function(self,angle,seconds)
            local origin=self:get_point()
            turn(self,angle,seconds)
            trace('TURN actor=%d x=%.1f y=%.1f request=%.1f actual=%.1f',self:get_id(),origin:get_x(),origin:get_y(),angle,self:get_facing())
        end
        local original=u.set_point
        u.set_point=function(self,...)
            trace('FORCED_POINT actor=%d',self:get_id())
            return original(self,...)
        end
        enemies[#enemies+1]=u''')
    if scene.name=='socket_scene.lua':
        # Inject normalized coordinates locally, never use system input.
        replace('field_hud.lua','local function blocked()', 'local function blocked(px,py)')
        replace('field_hud.lua','x, y = x * width, y * height','x, y = (px or x) * width, (py or y) * height')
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
    if queue:
        assert scene.name=='siege_probe.lua'
        replace('main.lua','at(3,function() run(1) end)','at(3,function() run(3) end)')
        manifest['queue']=True
    manifest.update(prefix=prefix,scene=scene.name,scripts={k:hashlib.sha256(v).hexdigest() for k,v in files.items()})
