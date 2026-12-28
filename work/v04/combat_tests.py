"""Reuse the v02 harness with v03/replay.py's D6 movement and native attack seams."""
from pathlib import Path
from native_adapter import simulate
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
src = here / "src"
sdk = Path(sys.argv[1]).resolve()
lua = next((Path.home() / ".vscode/extensions").glob("actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe"))
adapter = (here.parent / "v02/verify.py").read_text(encoding="utf8").split("HARNESS = r'''", 1)[1]
adapter = adapter.split("assertEq(wall.wood(), 2, 'initial wood", 1)[0]


def adapt(before, after):
    global adapter
    if adapter.count(before) != 1:
        raise ValueError(f"v02 adapter changed near {before!r}")
    adapter = adapter.replace(before, after)


adapt("    function u:get_attr(k)", """    function u:remove_state(k) self._states[k]=nil end
    function u:get_common_attack() return self.handle end
    u:set_attr('攻击范围',key==520010 and 125 or 110)
    u:set_attr('移动速度',key==520010 and 450 or 210)
    u:set_attr('攻击速度',key==520010 and 80 or 65)
    u:set_attr('攻击间隔',key==520010 and .85 or 1.35)
    u.handle={api_get_unit_attack_interval=function()
        return u:get_attr('攻击间隔')*100/u:get_attr('攻击速度')
    end}
    function u:get_attr(k)""")
adapt("local function step(dt)", "local movedAt=nowTime\nlocal function step(dt)")
adapt("260 * 0.05", "u:get_attr('移动速度') * (nowTime - movedAt)")
adapt("        best.fn()", "        movedAt=nowTime\n        best.fn()")
adapter=simulate(adapter)
adapter = adapter.replace('function p:get_x()', 'function p:get_z() return 0 end; function p:get_x()')
# The legacy adapter has no rendering engine. Keep this separate from field_tests.lua.
adapter = adapter.replace('dofile(mainPath)', "require('ecology').legacy=true; package.loaded.field_environment=function() end; dofile(mainPath)")
with tempfile.TemporaryDirectory(dir=here) as tmp:
    case = Path(tmp) / "combat.lua"
    case.write_text(adapter + (here / "combat_tests.lua").read_text(encoding="utf8"), encoding="utf8")
    subprocess.run([lua, case, "local", src / "main.lua", src / "?.lua", "1672", "941", tmp],
                   cwd=sdk, check=True)

    # Fill the second six-cell page before the real production input handlers and F8 are bound.
    more = (here / 'meme_extension_test.lua').read_text('utf8')
    setup, checks = more.split('-- run after startup')
    extra = adapter.replace("local camStore = require 'camera_store'", setup + "\nlocal camStore = require 'camera_store'")
    case.write_text(extra + checks, encoding='utf8')
    subprocess.run([lua, case, 'local', src / 'main.lua', src / '?.lua', '1672', '941', tmp],
                   cwd=sdk, check=True)

    # Replay the shipping game loop separately from the historical wave fixtures.
    setup = adapter.replace("require('ecology').legacy=true;", "package.loaded['y3.develop.arg']={}; require('ecology').seed=17;")
    case.write_text(setup + (here / 'ecology_replay.lua').read_text(encoding='utf8'), encoding='utf8')
    subprocess.run([lua, case, 'local', src / 'main.lua', src / '?.lua', '1672', '941', tmp], cwd=sdk, check=True)
