from pathlib import Path
import tempfile,subprocess,shutil
w=Path(__file__).resolve().parent
script=w/'unzip/Y3-Abyss-Demo0322/Abyss0322/maps/EntryMap/script'
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
prefix=(w/'audit/events.lua').read_text(encoding='utf8').split("if arg[10]=='windows' then\n    advance")[0]
prefix=prefix.replace('self.alpha=a;self.red=r;self.green=g','self.alpha=a;self.red=r;self.green=g;self.blue=b').replace('function obj:set_image(id)',"function obj:set_text_alignment(x,y) self.align=x end\n    function obj:set_image(id)")
prefix+=r'''
advance(1.5)
local function dump(tag)
 local function p(n)
    if not visible(n) or not n.w or not n.x or n.alpha==1 then return end
    if not n.image and (not n.text or n.text=='') then return end
    local l,b=bounds(n)
    local g,z=n,0
    while g and g.id~='CommandHUD' do z=z/1000+(g.z or 0)+.000001;g=g.parent end
    local cx,cy,cw,ch=0,0,W,1080
    local parent=n.parent
    if parent and (parent.id=='CommandHUD.hp_clip' or parent.id=='CommandHUD.portrait_clip') then
        cx,cy=bounds(parent)
        cw,ch=parent.w,parent.h
    end
    local s=height/1080
    print('DRAW',tag,z,l*s,height-(b+n.h)*s,n.w*s,n.h*s,n.image or 0,n.text or '',(n.font or 0)*s,n.align or '中',n.red or 255,n.green or 255,n.blue or 255,n.alpha or 255,cx*s,height-(cy+ch)*s,cw*s,ch*s)
 end
 for _,n in pairs(ui) do p(n) end
 for _,n in ipairs(children) do p(n) end
end
dump('list')
key('F8');advance(.15);dump('camera')
tap(90,203);dump('tools')
'''
(w/'review_ui.lua').write_text(prefix,encoding='utf8')
with tempfile.TemporaryDirectory(dir=w) as t:
 for f in (w.parents[1]/'outputs/Y3-Abyss-Demo0321/Abyss0321/maps/EntryMap/script').glob('abyss_camera_*.json'):shutil.copyfile(f,Path(t)/f.name)
 cmd=[lua,w/'review_ui.lua',w.parent/'duel/review/probe.lua','local','main.lua','./?.lua','1670','942','new',w/'audit/hud.lua',t]
 a=subprocess.run(cmd,cwd=script,capture_output=True)
 print(a.returncode,a.stderr.decode('utf8','replace')[-400:])
 (w/'draw.tsv').write_bytes(a.stdout.replace(b'\r',b''))
 a.check_returncode()
