from pathlib import Path
from tempfile import TemporaryDirectory
from subprocess import run

root = Path(__file__).resolve().parent
lua = next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
with TemporaryDirectory(dir=root) as tmp:
    a,b = [Path(tmp)/('SandboxC'+i) for i in '23']
    a.mkdir()
    b.mkdir()
    run([lua,'-',a,b],cwd=root,check=True,input=r"""
package.path='../sboxC2/src/?.lua;'..package.path
script_path=arg[1]..'/?.lua'
local old=require 'sandbox'
old.world.wood=83
assert(require('lab_store').save(old.spec,0))
local camera=require 'camera_store'
local cam=camera.default()
cam.distance=2800
assert(camera.save(cam,1920,1080,2800))
local merge=dofile('import_settings.lua')
local example={{id='tower2',values={cost=2,seconds=2,max=3},fields={{'cost','',0,99,1},{'seconds','',.5,12,.5},{'max','',1,30,1}}}}
local a,b=merge(example,{tower2={cost=6,seconds=-1}})
assert(a==1 and b==2 and example[1].values.cost==6 and example[1].values.seconds==2 and example[1].values.max==3)
local cfg=require 'sandbox'
local store=require 'lab_store'
local p=require 'presets'
local spec=cfg.spec
assert(store.load(spec).world.wood==83)
assert(not store.save(spec,0))
for _,i in ipairs({0,4,1.2,'1',false}) do
    assert(not p.exists(i) and not p.load(spec,i) and not p.save(spec,i))
end
for i=1,3 do
    assert(not p.exists(i) and not p.load(spec,i))
    cfg.world.wood=i
    assert(p.save(spec,i) and p.exists(i))
    cfg.world.wood=i+10
    assert(p.save(spec,i))
end
for i=1,3 do
    local t=p.load(spec,i)
    assert(t.world.wood==i+10 and not t.camera)
    t.world.wood=100
    assert(p.load(spec,i).world.wood==i+10 and cfg.world.wood==13)
end
cfg.world.wood=1.5
assert(not p.save(spec,1))
local path=arg[2]..'/abyss_lab_preset_1_2.json'
local f=assert(io.open(path,'rb'))
local data=f:read('a')
f:close()
local function replace(s)
    local file=assert(io.open(path,'wb'))
    assert(file:write(s))
    assert(file:close())
end
for _,s in ipairs({data..'!',data:sub(1,-3),data:gsub('wood":11','wood":-1'),data:gsub('wood":11','wood":11,"world.wood":11'),string.rep('x',65537)}) do
    replace(s)
    assert(p.load(spec,1).world.wood==1)
end
replace((data:gsub('"seq":2','"seq":1')))
cfg.world.wood=9
assert(not p.load(spec,1) and not p.save(spec,1))
replace('')
assert(p.save(spec,1) and p.load(spec,1).world.wood==9)
assert(store.load(spec).world.wood==83 and camera.load().distance==2800)
assert(not pcall(dofile,'import_settings.lua'))
print('PASS preset isolation, fallback, validation, migration and collision refusal')
""".encode())
