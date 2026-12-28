"""Surgical, count-checked seams for the V0.11 SDK and the three negative controls."""
from pathlib import Path
import shutil

HERE = Path(__file__).resolve().parent
FAULTS = ('none', 'hitbox', 'label', 'turn')


def instrument(sc, edit, fault):
    shutil.copyfile(HERE / 'rd_input.lua', sc / 'rd_input.lua')
    def patch(name, before, after):
        edit(sc, name + '.lua', before, after)

    for file, fn in [('camera02','mouse'), ('field_hud','cursor')]:
        patch(file, f'local function {fn}()', f"local function {fn}()\n    do return require('rd_input').uv() end")
    patch('wall', 'pcall(d.player.get_mouse_pos,d.player)', "pcall(require('rd_input').ground)")
    patch('main', 'pcall(player.get_mouse_pos, player)\n        if ok and pt',
          "pcall(require('rd_input').ground)\n        if ok and pt")
    patch('main', 'queue(b, d, false)', "queue(b, require('rd_input').packet(d,b,'down'), false)")
    patch('main', 'local item=pending[b]', "d=require('rd_input').packet(d,b,'up')\n            local item=pending[b]")
    patch('main', 'if mine(d) then command(k) end end)',
          "if mine(d) then require('rd_input').key(k); command(k) end end)")
    patch('main', "and camera.down() then command('F1')", "and camera.down() then require('rd_input').key('F1'); command('F1')")
    patch('main', 'return panel(player, function(k)', "return panel(player, function(k)\n            require('rd_input').widgetCommand(k)")
    patch('field_hud', 'if key then\n            bind(n,key,', """if key then
            require('rd_input').register(n,key,function() return enabled end)
            bind(n,key,""")
    patch('field_hud', 'card:set_visible(not not tip)', "require('rd_input').tip(tip,card)\n        card:set_visible(not not tip)")
    patch('structure_health', '    M.hide(used,count)', """    M.hide(used,count)
    require('rd_input').boxes(pool,labels,used,count)""")
    patch('structure_health', 'box.v4image:set_image(art[key].id)', 'box.rdKind=key\n        box.v4image:set_image(art[key].id)')
    patch('structure_health', 'label:set_text(value)', 'label.rdValue=value\n        label:set_text(value)')
    patch('wall', 'hit.windup,hit.due=w,now()+tide.attack(u,now(),hit.interval)',
          "hit.windup,hit.due=w,now()+tide.attack(u,now(),hit.interval)\n        require('rd_input').combat(u,w,hit)")

    if fault == 'hitbox':
        patch('battle_layout', 'local right=x-width+data.canvas[1]', 'local right=x-width+data.canvas[1]-14')
    elif fault == 'label':
        patch('structure_health', 'crowded>0 and -21* crowded or 11', 'crowded>0 and -21* crowded or (w.enemy and 11 or -3)')
    elif fault == 'turn':
        patch('tide', '    if k and k.fixedYaw and', '''    if k and k.rdTurn then
        local dt=y3.game.current_game_run_time()-k.rdTurn
        if dt>=.10 and dt<.34 then yaw=(yaw+180)%360 end
    end
    if k and k.fixedYaw and''')
        patch('tide', '    local rate=math.max(1,', '    k.rdTurn=k.rdTurn or t\n    local rate=math.max(1,')
    elif fault != 'none':
        raise ValueError(fault)
