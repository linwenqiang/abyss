"""Replay the inherited V0.3 scenarios with the frozen v02 adapter and the v03 game modules."""
from pathlib import Path
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
old = here.parent / "v02"
sdk = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else (
    here.parents[1] / "outputs/Y3-Abyss-Demo0332/Abyss0332/maps/EntryMap/script")
lua = next((Path.home() / ".vscode/extensions").glob("actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe"))
adapter = (old / "verify.py").read_text(encoding="utf8").split("HARNESS = r'''", 1)[1]
adapter = adapter.split("assertEq(wall.wood(), 2, 'initial wood", 1)[0]
tower = (old / "tower_test.lua").read_text(encoding="utf8")


def adapt(source, before, after):
    if source.count(before) != 1:
        raise ValueError(f"v02 adapter changed near {before!r}")
    return source.replace(before, after)


adapter = adapt(adapter, "    function u:get_attr(k)", "    u.handle={api_get_unit_attack_interval=function() return 1 end}\n"
                "    function u:get_common_attack() return self.handle end\n    function u:get_attr(k)")
adapter = adapt(adapter, "    function u:get_attr(k)", "    u:set_attr('攻击范围',110)\n    u:set_attr('移动速度',210)\n    function u:get_attr(k)")
# Only the historical pass-through assertions change. Keep the v02 files intact.
tower = adapt(tower, "not part.spec.blocks", "part.spec.blocks")
tower = adapt(tower, "assert(wall.lineClear(", "assert(not wall.lineClear(")
inputs = tower[:tower.index("local h\n")] + tower[tower.index("local function gesture"):tower.index("_G.AbyssV01Debug.command")]
tracked = adapt(adapter, "        best.fn()", "        if onMove then for _,u in pairs(units) do\n"
                "            if u:is_alive() then onMove(u) end\n        end end\n        best.fn()")
# Drive the replacement F8 fields, with the same tower range/damage assertions.
tower = tower[:tower.index('local function openTune')] + '''local R=require 'debug_registry'
local function edit(id,value)
    panel.show(true,'建筑')
    assert(panel.focus(id))
    for ch in tostring(value):gmatch('.') do panel.key('KEY_'..ch) end
    panel.key('ENTER')
    assert(R.read(id)==value)
end
''' + tower[tower.index("assert(h:get_attr"):]
tower = adapt(tower, "expectText(openTune(),'主角攻击 48')", "panel.show(true,'英雄');assert(R.read('hero.power')==48)")
tower = tower[:tower.index("local tune=openTune()")] + '''edit('build.damage',20)
edit('build.radius',650)
''' + tower[tower.index("key('F8')",tower.index("local tune=openTune()")):]
tower = adapt(tower,"assert(B.tower.radius==650 and B.tower.damage==20)","assert(B.runtime.tower.radius==650 and B.runtime.tower.damage==20)")
tower = adapt(tower,"assert(B.tower.radius==600 and B.tower.damage==15 and a:get_hp()==110)",'''assert(B.runtime.tower.radius==650 and B.runtime.tower.damage==20 and a:get_hp()==110)
assert(R.resetCategory('建筑'))
assert(B.runtime.tower.radius==600 and B.runtime.tower.damage==15)''')
tower = tower.replace('\nB.tower.radius=', '\nB.runtime.tower.radius=')
# The adapter does not chase. Verify both sides of the hero's actual range.
tower = adapt(tower, "local before=target:get_hp()", '''local start=target:get_point()
target:set_point(makePt(h._x+111,h._y))
fireEvent('单位-受到伤害时',hit)
assert(hit.damage==0,'out-of-range melee')
target:set_point(makePt(h._x+110,h._y))
hit.damage=h:get_attr('物理攻击')
local before=target:get_hp()''')
tower = adapt(tower, "print('PASS builder attribute", "target:set_point(start)\nprint('PASS builder attribute")
d6 = (here.parent / 'v03/d6_test.lua').read_text(encoding='utf8')
d6 = adapt(d6,"assert(not ok and why:find('已建满') and wall.wood()==before and wall.count(kind)==limit)",
           '''assert(ok and wall.wood()==before and wall.count(kind)==limit)
    wall.cancel()
    build(kind,125,1175)
    assert(wall.count(kind)==limit+1)''').replace("wall/tower limits","wall/tower expansion")
d6=adapt(d6,"job(test,'维修')",'''foe:set_hp(0)
job(test,'维修')''')
src = here / "src"

# V4 removes the category tabs. Drive the direct tower key and exercise
# insufficient-material preview validation through the underlying order API.
tower=tower.replace("key('Q')","key('W')")
tower=adapt(tower,"wall.setWood(1)\nkey('W')","wall.setWood(1)\nkey('W')\nassert(not wall.previewing())\nassert(wall.begin(playerObj,h,'tower'))")
tower=adapt(tower,"and wall.wood()==1)\nkey('ESCAPE')","and wall.wood()==1)\nwall.cancel()")
tower=adapt(tower,"gesture('LEFT',site)\nwall.addWood(2)","gesture('LEFT',site)\nkey('F1')\nwall.addWood(2)")
tower=adapt(tower,"assert(T.circle()==built and select(2,T.circle())==650)","assert(not T.circle())\ngesture('LEFT',site)\nassert(T.circle()==built and select(2,T.circle())==650)")
d1=(here.parent/'v03/replay.lua').read_text(encoding='utf8')
d1=d1[:d1.index('    for _,tab')] + '''    wall.setWood(0)
    key('Q')
    key('W')
    assert(not wall.previewing() and wall.wood()==0)
''' + d1[d1.index('end\n\nlocal function routes'):]
with tempfile.TemporaryDirectory(dir=here) as tmp:
    def run(name, code, width=1672, height=941):
        case = Path(tmp) / name
        prefs = Path(tmp) / (name + str(width))
        prefs.mkdir()
        case.write_text(code, encoding="utf8")
        result = subprocess.run([lua, case, "local", src / "main.lua", src / "?.lua",
                                 str(width), str(height), prefs], cwd=sdk)
        if result.returncode:
            sys.exit(result.returncode)

    run("building.lua",adapter.split("dofile(mainPath)")[0]+(here/"build_test.lua").read_text(encoding="utf8"))
    run("d1.lua", "local onMove\n" + tracked + inputs + d1)
    for width, height in [(1672, 941), (1280, 720), (1920, 1080), (2560, 1080), (1024, 768)]:
        run("tower.lua", adapter + tower, width, height)
    run("d2.lua", adapter + inputs + (here.parent / "v03/d2_test.lua").read_text(encoding="utf8").replace("clickHud('拆除')","clickHud('D  拆除')"))
    d3=(here.parent / "v03/d3_test.lua").read_text(encoding="utf8")
    d3=adapt(d3,"command('INTERNAL_CLEAR_ENEMIES')","assert(require('debug_registry').apply('game.end'))")
    run("d3.lua", adapter + inputs + d3)
    run("d4.lua", adapter + inputs + (here.parent / "v03/d4_test.lua").read_text(encoding="utf8").replace("assert(not healthText._vis,'full health should clear the floating bar')","assert(healthText._vis and wall.selection()==t);gesture('LEFT',h:get_point(),h);step(.12);assert(not healthText._vis);gesture('LEFT',p,t.bow)").replace("w.hp=143","w.hp=143;step(.12)").replace("button('维修')","button('R  维修')"))
    d5=(here.parent / "v03/d5_test.lua").read_text(encoding="utf8")
    d5=adapt(d5,"assert(u._target==h and #wall.hits()==0)","""if n==0 then assert(u._target==h and #wall.hits()==0)
        else assert(#wall.hits()>0 and wall.hits()[1].target==mid.id) end""")
    d5=adapt(d5,"assert(inspect(nowTime+.01).reason=='近战')","assert(inspect(nowTime+.01).target==a.id)")
    d5=adapt(d5,"assert(wall.decision(u).target==0 and u._target==h)","assert(wall.decision(u).target==a.id and u._target~=h)")
    d5=adapt(d5,"assert(wall.decision(u).target==a.id and u._target~=h)",'''assert(wall.decision(u).target==a.id and u._target~=h)
u:set_attr('移动速度',0)
assert(wall.hunt(u,h)==a,'stationary attacker lost reachable target')
u:set_attr('移动速度',210)''')
    run("d5.lua", adapter + inputs + d5)
    # D6 measures time across multiple timers. Advance movement once per elapsed
    # second of simulation, independently of HUD and route callback frequency.
    timed = adapt(adapter, "local function step(dt)", "local movedAt=nowTime\nlocal function step(dt)")
    timed = adapt(timed, "260 * 0.05", "u:get_attr('移动速度') * (nowTime - movedAt)")
    timed = adapt(timed, "        best.fn()", "        movedAt=nowTime\n        best.fn()")
    # D6 only. Hero range and both attack periods from Y3. Keep the adapter's
    # movement speed and scorpion range assumptions isolated from the game.
    timed = adapt(timed, "u:set_attr('攻击范围',110)", "u:set_attr('攻击范围',key==520010 and 125 or 110)")
    timed = adapt(timed, "api_get_unit_attack_interval=function() return 1 end",
                  "api_get_unit_attack_interval=function() return key==520010 and 1.0625 or 2.0769 end")
    timed = adapt(timed, "        self._moving = true", "        self._target=nil\n        self._moving = true")
    run("natural.lua",timed + (here/"natural_test.lua").read_text(encoding="utf8"))
    run("d6.lua", timed + inputs + d6)
