"""Compare actual 03.3.2, V03 and V04 custom pan kernels under the same time inputs."""
from pathlib import Path
import sys, subprocess, tempfile
here=Path(__file__).resolve().parent
root=Path(sys.argv[1])
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
cases=[root/'outputs/Y3-Abyss-Demo0332/Abyss0332/maps/EntryMap/script',root/'outputs/V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612/maps/EntryMap/script',here/'src']
fixture=here/'private/legacy/outputs/Y3-Abyss-Demo0332/Abyss0332/maps/EntryMap/script'
if (fixture/'camera02.lua').exists():cases[0]=fixture
def extract(path):
    s=(path/'camera02.lua').read_text(encoding='utf8')
    speeds=next(line for line in s.splitlines() if 'local speeds=' in line)
    code=s[s.index('local tau=.035'):s.index('if math.abs(det)<.001 then return end',s.index('local tau=.035'))]
    return speeds+'\nlocal settings={speed=3,smooth=1}\nlocal vx,vy=0,0\nreturn function(dx,dy,dt)\n'+code+'return sx,sy end'
with tempfile.TemporaryDirectory(dir=here) as tmp:
    code=Path(tmp)/'route.lua'
    code.write_text('local paths={'+','.join('(function()\n'+extract(p)+'\nend)' for p in cases)+'}'+"""
for _,fps in ipairs({30,60,120}) do
  local a,b,c=paths[1](),paths[2](),paths[3]()
  local x,y=0,0
  for _,dir in ipairs({{1,0},{-1,0},{0,0},{1,1},{0,0}}) do
    for i=1,fps/2 do
      local dx,dy=dir[1],dir[2]
      local u,v=a(dx,dy,1/fps)
      local m,n=b(dx,dy,1/fps)
      local p,q=c(dx,dy,1/fps)
      assert(u==p and v==q and m==p and n==q)
      x,y=x+p,y+q
    end
    print(fps,dir[1],dir[2],x,y)
  end
  assert(math.abs(math.sqrt(x*x+y*y)-.4)<.001)
end
""",encoding='utf8')
    subprocess.run([lua,code],check=True)
