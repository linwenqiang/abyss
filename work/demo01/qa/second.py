from pathlib import Path
q=Path(__file__).resolve().parent
w=q.parent
def save(path,s):path.write_text(s,encoding='utf8')
p=w/'target/pointer.lua'
s=p.read_text(encoding='utf8')
assert 'local function pulse' not in s
s=s.replace('local active',(q/'marker.lua').read_text(encoding='utf8')+'\nlocal active')
s=s.replace('    local last = active','    if arrows then for _,n in ipairs(arrows) do n:set_visible(false) end end\n    local last = active')
s=s.replace('start_marker(point)','start_marker(point,player,cx,cy)').replace('M.mark(point, player)','M.mark(point, player,cx,cy)').replace('pcall(start_marker, point)','pcall(start_marker, point,player,cx,cy)')
s=s.replace('    active = marker','    active = marker\n    pcall(pulse,player,point,cx,cy,0)').replace('        local s = finish','        pcall(pulse,player,point,cx,cy,tick/steps)\n        local s = finish')
save(p,s)
s=(w/'build.py').read_text(encoding='utf8').replace("'PlayTest'","'RetryProbe'")
save(w/'build2.py',s)
q2=w/'qa2'
q2.mkdir(exist_ok=True)
s=(q/'prepare.py').read_text(encoding='utf8').replace("'ColdTest'","'RetryCold'").replace("'PlayTest'","'RetryProbe'").replace("(qa/'run.lua')","(w/'qa/run.lua')")
s+=r"""
s=s.replace('ColdTest','RetryCold').replace('PlayTest','RetryProbe').replace('Y3Abyss_','Y3Field_').replace('\\qa\\','\\qa2\\').replace('\\qa"','\\qa2"')
assert r'\qa2\session.log' in s and 'RetryProbe' in s
(qa/'Fixed.cs').write_text(s,encoding='utf8')
"""
save(q2/'prepare.py',s)
r=q/'run.lua'
s=r.read_text(encoding='utf8')
s=s.replace('{-40,-311}', '{-40,-311},{110,-300},{240,-30},{42,-40},{80,166}')
s=s.replace("shot('02_marker')","trace('HUD_X block=%.1f key=%.1f',y3.ui.get_ui(player,'CommandHUD.block'):get_absolute_x(),y3.ui.get_ui(player,'CommandHUD.block.commands.slot03.click'):get_absolute_x());shot('02_marker')")
save(r,s)
