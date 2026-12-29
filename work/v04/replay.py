"""Exercise construction and sustained siege against the current game with the frozen v02 adapter."""
from pathlib import Path
from native_adapter import simulate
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
def adapt(source, before, after):
    if source.count(before) != 1:
        raise ValueError(f"v02 adapter changed near {before!r}")
    return source.replace(before, after)


adapter = adapt(adapter, "    function u:get_attr(k)", "    u.handle={api_get_unit_attack_interval=function() return 1 end}\n"
                "    function u:get_common_attack() return self.handle end\n    function u:get_attr(k)")
adapter = adapt(adapter, "    function u:get_attr(k)", "    u:set_attr('攻击范围',110)\n    u:set_attr('移动速度',210)\n    function u:get_attr(k)")
# Keep inherited maps on their original monster table and walking construction mode.
# combat_tests.py and loop_test.lua exercise the actual V07 defaults separately.
adapter=adapt(adapter,'dofile(mainPath)', '''local legacyTide=require 'tide'
legacyTide.pick=function() local k=legacyTide.manual();k.id='legacy';return k end
legacyTide.count=function(i) return math.min(i,3) end
require('combat_debug').total=3
require('buildings').rules.remote=false
dofile(mainPath)''')
adapter = adapt(adapter, "    function u:get_attr(k)", "    function u:remove_state(k) self._states[k]=nil end; function u:get_attr(k)")
src = here / "src"

# Keep the frozen siege schedule stable. Scorpion review phases are keyed by
# combat ID modulo six. Pure preview handles have no collision or AI membership.
adapter=adapt(adapter,'local nextUid = 1','local nextUid,previewUid = 1,-1')
adapter=adapt(adapter,'local id = nextUid; nextUid = nextUid + 1','''local id
    if key==520034 then id=previewUid;previewUid=previewUid-1
    else id=nextUid;nextUid=nextUid+1 end''')
adapter=simulate(adapter)
adapter = adapter.replace('function p:get_x()', 'function p:get_z() return 0 end; function p:get_x()')
# The legacy adapter has no rendering engine. Keep this separate from field_tests.lua.
adapter = adapter.replace('dofile(mainPath)', "require('ecology').legacy=true; package.loaded.field_environment=function() end; dofile(mainPath)")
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

# 旧墙塔价目、快捷键与退费断言仅对其发布版本有效。单独报告，避免把旧版通过数算到新版。
if "--baseline" in sys.argv:
    ref = "61dcc4d93f732ea85c423a07e0c82b623dcb31ce"
    print("HISTORICAL ONLY Native-8701", ref, flush=True)
    with tempfile.TemporaryDirectory(dir=here.parent) as folder:
        path = Path(folder)
        names = subprocess.check_output(["git", "ls-tree", "-r", "--name-only", ref, "src"], cwd=here).decode().splitlines()
        for name in ["replay.py", "build_test.lua", "natural_test.lua", *names]:
            target = path / name
            target.parent.mkdir(exist_ok=True, parents=True)
            target.write_bytes(subprocess.check_output(["git", "show", f"{ref}:work/v04/{name}"], cwd=here))
        subprocess.run([sys.executable, "-B", "-X", "utf8", path / "replay.py", sdk], check=True)
