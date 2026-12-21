"""Instrument only the noninteractive copy. Keep the packaged player code clean."""
import hashlib
import uuid
from pathlib import Path


def instrument(files, scene, manifest):
    assert scene.resolve().parent == Path(__file__).resolve().parent
    assert scene.name in {f'd{i}.lua' for i in range(1, 7)} | {'p1.lua', 'compare.lua', 'regrow.lua'}
    prefix = 'ab03_' + uuid.uuid4().hex + '_'

    def replace(name, old, new):
        assert files[name].count(old.encode()) == 1, old
        files[name] = files[name].replace(old.encode(), new.encode())

    replace('main.lua', '    fitWindow(false)', '    -- Private desktop keeps display settings.')
    cam = files['camera02.lua'].decode()
    start = cam.index('local function mouse()')
    replace('camera02.lua', cam[start:cam.index('\nend', start)],
            'local function mouse() return .5,.5')
    replace('camera02.lua', 'y3.camera.set_moving_with_mouse(player,not panelDrag and not anchor and not preview and settings.edge==1 and settings.speed==0)',
            'y3.camera.set_moving_with_mouse(player,false)')
    replace('wall.lua', 'local ok,p=pcall(d.player.get_mouse_pos,d.player)',
            'local ok,p=true,at(325,125)')
    if scene.name in {'d6.lua', 'compare.lua'}:
        # Only the private copy observes hits. The live game has no QA timers.
        publish = '    instances[w.id]=w'
        replace('wall.lua', publish, publish + """
    trace('SITE round=%d target=%d kind=%s xy=%.3f,%.3f',round,w.id,w.kind,w.x,w.y)""")
        lethal = "    if hit.lethal then w.state='已摧毁' end"
        replace('wall.lua', lethal, """
    local ordinal=#history
    local function sample(phase)
        local p=(w.unit or w.mast):get_point()
        local q=w.bow and w.bow:get_point()
        local bow=q and ('%.4f,%.4f'):format(q:get_x(),q:get_y()) or '-'
        trace('FIXED round=%d hit=%d target=%d phase=%s body=%.4f,%.4f bow=%s',
            hit.round,ordinal,w.id,phase,p:get_x(),p:get_y(),bow)
    end
    sample('impact')
    if not hit.lethal then
        y3.timer.wait(.7,function()
            if M.valid(w) then sample('settled') end
        end)
    end
""" + lethal)
    files['main.lua'] += b'\n' + (scene.parent / 'private.lua').read_bytes().replace(
        b'PREFIX', prefix.encode()) + b'\n' + scene.read_bytes()
    manifest.update(prefix=prefix, scene=scene.name,
                    scripts={k: hashlib.sha256(v).hexdigest() for k, v in files.items()})
