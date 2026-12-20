"""Replay #60 through #65 with the frozen v02 adapter and the v03 game modules."""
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
src = here / "src"
with tempfile.TemporaryDirectory(dir=here) as tmp:
    def run(name, code, width=1672, height=941):
        case = Path(tmp) / name
        case.write_text(code, encoding="utf8")
        result = subprocess.run([lua, case, "local", src / "main.lua", src / "?.lua",
                                 str(width), str(height), tmp], cwd=sdk)
        if result.returncode:
            sys.exit(result.returncode)

    run("d1.lua", "local onMove\n" + tracked + inputs + (here / "replay.lua").read_text(encoding="utf8"))
    for width, height in [(1672, 941), (1280, 720), (1920, 1080), (2560, 1080), (1024, 768)]:
        run("tower.lua", adapter + tower, width, height)
    run("d2.lua", adapter + inputs + (here / "d2_test.lua").read_text(encoding="utf8"))
    run("d3.lua", adapter + inputs + (here / "d3_test.lua").read_text(encoding="utf8"))
    run("d4.lua", adapter + inputs + (here / "d4_test.lua").read_text(encoding="utf8"))
    run("d5.lua", adapter + inputs + (here / "d5_test.lua").read_text(encoding="utf8"))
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
    run("d6.lua", timed + inputs + (here / "d6_test.lua").read_text(encoding="utf8"))
