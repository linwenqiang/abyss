from pathlib import Path
import re,sys,json,shutil
w=Path(__file__).resolve().parent
prev=w.parent/'demo0321'
src=w/'src'
sys.path.insert(0,str(w.parent))
from handoff import merge_f7
def read(f):return f.read_text(encoding='utf-8-sig')
def write(f,s):f.write_text(s,encoding='utf8')
def questions():
    rows=merge_f7('03.2.2',[['bottom','鼠标推到屏幕下沿','窗口不挡，鼠标不跑出'],['pan','上下推边，再反向','到边有提示，反向能走']])
    assert [t[0] for t in rows]==['bottom','pan','console_drag','console_switch','hud_live','hud_layout']
    assert all(len(t)<=15 and "'" not in t and '\\' not in t for row in rows for t in row)
    old=read(prev/'src/checklist.lua')
    data=old[old.index('local function now'):old.index('local function paint(')]
    change=old[old.index('local function change'):old.index('    paint(stored')]
    init=old[old.index('    local ok,record,damaged=pcall(latest)'):old.index('    M.toggle()\nend\nreturn M')]
    s="""-- 03.2.2 反馈与面板分离。只保存玩家主动做出的判定。
local M={}
local items={
"""+''.join("    {'%s','%s','%s'},\n"%tuple(row) for row in rows)+"""}
local marks,evidence,diagnose={},{},nil
M.items,M.marks,M.status=items,marks,'本机保存'
"""+data+change.replace('local function change','function M.change')+"""    M.status=stored and '已保存' or '仅本局生效'
    return stored
end

function M.init(owner,getContext)
    diagnose=getContext
"""+init.replace('paint(not ok','M.status=(not ok')+"""end
return M
"""
    write(src/'checklist.lua',s.replace('0321','0322'))
    s=read(prev/'report/read_feedback.py').replace('0321','0322').replace('03.2.1','03.2.2')
    labels=['下沿与窗口','镜头推边','视距拖动与推边开关','共用控制台与验收反馈','头像选择与实时生命','空槽与建造操作']
    s=s[:s.index('ITEMS =')]+ 'ITEMS = (\n'+''.join('    '+repr((a[0],b))+',\n' for a,b in zip(rows,labels))+')\n'+s[s.index('\n\ndef parse'):]
    write(w/'report/read_feedback.py',s)
def main():
    s=read(prev/'src/main.lua').replace('Abyss0321','Abyss0322')
    s=s.replace('local function blocked() return camera.blocked() or checklist.blocked() end',"""local hudBlocked
local function onHud() return hudBlocked and hudBlocked() or false end
local function blocked() return camera.blocked() or onHud() end""")
    s=s.replace('index<=2','index<=4').replace("and wall.nearCore(hero))","and wall.nearCore(hero),hero,beast)")
    s=s.replace('camera.init(player,function() return hero end,checklist.blocked,', 'camera.init(player,function() return hero end,onHud,')
    s=s.replace("    if k=='R' then reset(); return end\n    if k=='F8' then checklist.close(); camera.toggle(); return end\n    if k=='F7' then camera.close(); checklist.toggle(); return end","""    if k=='F8' then camera.toggle('camera'); return end
    if k=='F7' then camera.toggle('list'); return end
    if k=='ESCAPE' and camera.escape() then return end
    if camera.typing() then return end
    if k=='R' then reset(); return end
    if k=='HERO' then selected='hero'; aim=false; refresh(); return end""")
    s=s.replace('if mine(d) and camera.down()', 'if mine(d) and not camera.typing() and camera.down()')
    s=s.replace('local ok,result=xpcall(function() return panel','local ok,result,guard=xpcall(function() return panel')
    s=s.replace("if ok then hud=result else","if ok then hud,hudBlocked=result,guard else")
    s=s.replace("    if not ready then trace('LIST_ERROR %s',tostring(err));checklist.close() end","    if not ready then trace('LIST_ERROR %s',tostring(err)) end")
    s=s.replace("    reset()\n    y3.timer.loop", """    reset()
    if ready then
        local shown,msg=pcall(camera.toggle,'list')
        if not shown then trace('CONSOLE_ERROR %s',tostring(msg)) end
    end
    y3.timer.loop""")
    assert 'checklist.blocked' not in s and "camera.toggle('camera')" in s
    s=s.replace("    if (stage~='fight' and stage~='field') or not live(hero) then return end\n    if stage=='fight' and now()", "    if (stage~='fight' and stage~='field') or not live(hero) then paint(); return end\n    if stage=='fight' and now()")
    s=s.replace('return panel(player,function(k)\n        command(k)', 'return panel(player,function(k)\n        if camera.typing() then camera.escape() end\n        command(k)')
    s=s.replace('if not mine(d) or d.blocked or blocked() or not live(hero) then return end','if not mine(d) or d.blocked or blocked() or not live(hero) then return end\n    if camera.typing() then camera.escape() end')
    assert s.count('if camera.typing() then camera.escape() end')==2 and 'then paint(); return end' in s
    write(src/'main.lua',s)
    for sub,f in [('hud','field_hud.lua'),('console','camera02.lua'),('console','camera_panel.lua')]:
        path=w/sub/f
        if path.exists():shutil.copyfile(path,src/f)
if __name__=='__main__':
    shutil.copyfile(prev/'pack.cjs',w/'pack.cjs')
    build=read(prev/'build.py').replace('0321','0322').replace('905188177','905188178')
    build=build.replace("for f in src.glob", """from generate import questions,main
from assets import import_all,pack_ui
questions()
main()
images=import_all()
for f in src.glob""").replace("subprocess.run([sys.executable,'-B',w/'audit/check.py'", """pack_ui(images)
if '--stage' in sys.argv:sys.exit(0)
subprocess.run([sys.executable,'-B',w/'audit/check.py'""")
    write(w/'build.py',build)
    questions();main()
