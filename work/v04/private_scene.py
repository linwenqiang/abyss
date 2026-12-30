"""Only instrument the isolated copy. No user input or display changes."""
import hashlib
import uuid
from pathlib import Path
from scene_manifest import ALLOWED, FIXED_POINTER, HUD_PROBES, LIVE, WATCH_MOVEMENT

def instrument(files, scene, manifest, queue=False):
    here=Path(__file__).resolve().parent
    assert scene.name in ALLOWED and scene.resolve()==here/scene.name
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
    replace('camera02.lua','y3.camera.set_moving_with_mouse(player,edgeArmed and not panelInput and not panelDrag and not anchor and not preview and settings.edge==1 and settings.speed==0)','y3.camera.set_moving_with_mouse(player,false)')
    replace('wall.lua','local ok,p=pcall(d.player.get_mouse_pos,d.player)',"local ok,p=true,require('battle_layout').cursor or at(325,125)" if scene.name in ('model_scene.lua','grid_scene.lua') else 'local ok,p=true,at(325,125)' )
    if scene.name=='drag_scene.lua':
        replace('camera02.lua','local function mouse()', '''local function mouse()
    local cursor=require 'battle_layout'
    if cursor.panelX then return cursor.panelX,cursor.panelY end''')
    if scene.name in ('model_scene.lua','grid_scene.lua'):
        replace('main.lua',"require 'y3'",'''require 'y3'
do
    local Unit=y3.unit
    local original=assert(Unit.set_scale)
    function Unit:set_scale(value)
        original(self,value)
        self.measuredScale=value
        self.scaleWrites=(self.scaleWrites or 0)+1
    end
end
''')
    if scene.name=='model_scene.lua':
        files['field_hud.lua']=files['field_hud.lua'].replace(b'\r\n',b'\n')
        replace('field_hud.lua', "n:add_fast_event('左键-按下', function()\n                consume()", "local function pressed()\n                consume()")
        replace('field_hud.lua', "            end)\n        end\n    end\n    local function place", '''            end
            n:add_fast_event('左键-按下',pressed)
            if type(key)=='string' and key:match('^FORM') then require('battle_layout')[key]=pressed end
        end
    end
    local function place''')
    if scene.name=='insert_scene.lua':
        replace('camera02.lua', "player:is_key_pressed('F1')", "require('battle_layout').followProbe")
    if scene.name=='crowd_scene.lua':
        def after(name,marker,body):
            replace(name,marker,marker+'\n'+body)
        after('structure_health.lua','    M.layout=placed','    layout.auditBars={};layout.auditWarnings={}')
        after('structure_health.lua',"            sprite('hp_track',x,y,bar,11,18)",'''            if w.enemy then
                local id=w
                local m=scale*h/1080
                local prev=layout.auditBars[id]
                layout.auditBars[id]={x*m,h-(y+11)*m,bar*m,11*m,prev and prev[5]+1 or 1}
            end''')
        after('wall.lua','        if not left then return end', '''        if label:find('破绽') then
            local a,b=y3.game.world_pos_to_camera_pos(p)
            local s=y3.ui.get_window_height()/1080
            local r=require('battle_layout').auditWarnings
            r[#r+1]={a+left*s,y3.ui.get_window_height()-b-bottom*s,math.min(286,math.max(88,utf8.len(label)*22+8))*s,32*s}
        end''')
        after('field_hud.lua','        bossPanel:set_visible(bossVisible)',"        require('battle_layout').auditTop=bossVisible")
        after('main.lua','        grove.draw(now())',"        require('battle_layout').sampleCrowd(now())")
    if scene.name=='hit_scene.lua':
        hook="require('battle_layout').hitProbe"
        for name,marker,event in [
            ('tower.lua','w.shot={target=u,started=t,due=t+math.min(.16,interval*.4)}',"start',u,w.ready"),
            ('tower.lua','local actual=hp-(live(u) and u:get_hp() or 0)',"deal',u,actual"),
            ('combat_fx.lua',"push('hurt',x,y,t,cyan,53,x-(a or x-1),y-(b or y))","hurt',u"),
            ('main.lua','        grove.draw(now())',"tick'")]:
            replace(name,marker,marker+"; "+hook+"('"+event+")")
        marker='line(x+(u-x)*(f-.32),y+(v-y)*(f-.32),x+(u-x)*f,y+(v-y)*f,3,gold,245,8)'
        replace('tower_ring.lua',marker,marker+"; "+hook+"('line',nil,f)")
    if scene.name in ('bench_scene.lua','high_scene.lua'):
        replace('scorpion.lua','if #group>1 then spacing.assign(group) end','local since=python.debug_ns_timestamp(); if #group>1 then spacing.assign(group) end; spacing.cost=(python.debug_ns_timestamp()-since)/1e6')
        replace('wall.lua','        attacks=live(builder)', '        local since=python.debug_ns_timestamp(); attacks=live(builder)')
        replace('wall.lua','brain.pack(enemies,builder,M.hunt) or {}','brain.pack(enemies,builder,M.hunt) or {}; M.packCost=(python.debug_ns_timestamp()-since)/1e6')
        replace('field_environment.lua','local function animate()', "local wall=require 'wall'; local function animate() local since=python.debug_ns_timestamp()")
        replace('field_environment.lua','if frame==60 then','wall.profileDecor=(python.debug_ns_timestamp()-since)/1e6; if frame==60 then')
        replace('main.lua','        wall.defend(now()', '        local since=python.debug_ns_timestamp(); wall.defend(now()')
        replace('main.lua','        grove.draw(now())','        wall.profileDefense=(python.debug_ns_timestamp()-since)/1e6; grove.draw(now())')
    if scene.name in ('natural_scene.lua','insert_scene.lua'):
        replace('combat_sound.lua','local token=args and args.lua_abyss_quit',"local token=string.rep('b',32)")
    if scene.name=='sound_scene.lua':
        replace('main.lua','    enemy = y3.player(players.enemy_id)', '''    GameAPI.set_background_music_volume(explorer.player.handle,0)
    GameAPI.set_battle_music_volume(explorer.player.handle,0)
    enemy = y3.player(players.enemy_id)''')
    if scene.name=='interaction_scene.lua':
        replace('wall.lua',"local ok,p=true,require('battle_layout').cursor or at(325,125)" if scene.name in ('model_scene.lua','grid_scene.lua') else 'local ok,p=true,at(325,125)' ,"local ok,p=true,require('battle_layout').world")
        replace('main.lua','local ok, pt = pcall(explorer.player.get_mouse_pos, explorer.player)',"local ok, pt=true,require('battle_layout').world")
        replace('field_hud.lua','local function cursor()', '''local function cursor()
        local p=require('battle_layout').world
        if p then
            local x,y=y3.game.world_pos_to_camera_pos(p)
            return x/y3.ui.get_window_width(),y/y3.ui.get_window_height()
        end
        if not p then return .5,.5 end''')
    if scene.name in ('rim_scene.lua','traverse_scene.lua'):
        replace('camera02.lua','local function mouse()',"""local function mouse()
    local p=require('battle_layout').probe
    if p then return p[1],p[2] end""")
        replace('camera02.lua','local function arrows()',"""local function arrows()
    if require('battle_layout').down then return 0,-1 end""")
    if scene.name in FIXED_POINTER:
        replace('camera02.lua','if t>=20 and t<20.5','if t>=0 then return .5,.5 end\n    if t>=20 and t<20.5')
    if scene.name in HUD_PROBES:
        replace('field_hud.lua','local function cursor()', '''local function cursor()
        local p=require('battle_layout').probe
        if p then return p[1],p[2] end''')
    if scene.name=='loop_scene.lua':
        replace('camera02.lua','if t>=20 and t<20.5', '''if t>=29 and t<29.21 then return .994,.5 end
    if t>=0 then return .5,.5 end
    if t>=20 and t<20.5''')
    if scene.name in ('plate_scene.lua','skins_scene.lua','range_scene.lua','visibility_scene.lua','steady_scene.lua','wide_scene.lua','fusion_scene.lua','tour_scene.lua','contrast_scene.lua','crowd_scene.lua','hit_scene.lua','drag_scene.lua','model_scene.lua','home_scene.lua','grid_scene.lua','relock_scene.lua','aggro_scene.lua','frontier_scene.lua','native_scene.lua','core_scene.lua','pan_scene.lua','biomes_scene.lua','swing_scene.lua'):
        # An inactive desktop has no player pointer. Do not hover passing objects.
        replace('main.lua','local ok, pt = pcall(explorer.player.get_mouse_pos, explorer.player)','local ok, pt=true,nil')
    if scene.name=='natural_scene.lua':
        # A passing economy route must never buy resources, alter actors, skip a wave or call F8.
        route=scene.read_text(encoding='utf8')
        for forbidden in ('debug_registry','AbyssV01Debug','combat.apply','set_hp(','set_attr(','set_point(',
                          'wall.addWood','wall.setWood','wall.unlock','meme.grant','meme.swap','spawnGroup(',
                          'INTERNAL_RESET','game.now','game.first','SPACE','set_game_speed','command(\'V\')'):
            assert forbidden not in route,forbidden
        replace('main.lua','local ok, pt = pcall(explorer.player.get_mouse_pos, explorer.player)','local ok, pt=true,nil')
    if scene.name=='contact_scene.lua':
        replace('main.lua','    if ours and (not combat.vulnerable()',"""    if ours then
        trace('CONTACT_SWING t=%.2f gap=%.2f range=%g clear=%s order=%s focus=%s raw=%.2f',now(),
            dist(explorer.hero:get_point(),u:get_point()),explorer.hero:get_attr('攻击范围'),tostring(wall.lineClear(explorer.hero:get_point(),u:get_point())),
            input.order,tostring(input.beast==u),d.damage_instance:get_damage())
        trace('CONTACT_BODY hero=%g target=%g normal=%s common=%s',explorer.hero:get_collision_radius(),u:get_collision_radius(),tostring(d.is_normal_hit),tostring(d.ability==explorer.hero:get_common_attack()))
    end
    if ours and (not combat.vulnerable()""")
    if scene.name in WATCH_MOVEMENT and scene.name!='ecology_scene.lua':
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
    if scene.name=='lifecycle_scene.lua':
        replace('camera_panel.lua','\nreturn M\n','''
function M.privateAction(key,id)
    for _,h in ipairs(hits) do
        if h.key==key and (not id or h.d and h.d.id==id) and not h.off then
            activate(h)
            refresh()
            return true
        end
    end
end
function M.privateState() return view.category,view.guide,view.first,view.max end
return M
''')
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
    if scene.name in LIVE:
        frame=(here/'private_frame.lua').read_bytes()
        manifest['frame_sha256']=hashlib.sha256(frame).hexdigest()
        files['main.lua']+=b'\n'+frame.replace(b'PREFIX',prefix.encode())
    files['main.lua']+=b'\n'+scene.read_bytes().replace(b'PREFIX',prefix.encode())
    if scene.name=='bench_scene.lua' and manifest.get('route')=='5500':
        old=scene.read_bytes()
        assert old.count(b'4200')==3 and files['main.lua'].endswith(old)
        files['main.lua']=files['main.lua'][:-len(old)]+old.replace(b'4200',b'5500')
    if scene.name in ('plate_scene.lua','visibility_scene.lua'):
        assert manifest['seed'] in (17,1798621063)
        replace('main.lua','PROBE_SEED',str(manifest['seed']))
        if not manifest['anchors']:
            for key in ['grove.lua','structure_health.lua','wall.lua']:
                files[key]=files[key].replace(b'y3.scene_ui',b'false')
    if queue:
        assert scene.name=='siege_probe.lua'
        replace('main.lua','at(3,function() run(1) end)','at(3,function() run(3) end)')
        manifest['queue']=True
    manifest.update(prefix=prefix,scene=scene.name,scene_sha256=hashlib.sha256(scene.read_bytes()).hexdigest(),scripts={k:hashlib.sha256(v).hexdigest() for k,v in files.items()})
