"""Offline reconstruction of old logged clicks, then project the same targets with changed focus."""
from pathlib import Path
import argparse, math, re, runpy, subprocess
from run import DEMO, SCRIPT, A, lua

def replay(project):
    old=DEMO.parent/'demo01'
    camera=runpy.run_path(str(old/'projection/project.py'))
    log=(old/'qa2/RetryProbe.txt').read_text(encoding='utf8')
    facing,x0,y0=map(float,re.search(r'FACING a=([-\d.]+) pos=([-\d.]+),([-\d.]+)',log).groups())
    samples=re.findall(r'SCREEN n=(\d+) x=(-?\d+) y=(-?\d+) screen=([\d.]+),([\d.]+) ok=(\w+) part=([\w-]+)',log)
    labels='top-orange bottom-orange top-tip bottom-tip top-inner bottom-inner top-root bottom-root top-out bottom-out gap bottom-nearby top-nearby top-palm bottom-palm gap-lower below'.split()
    assert [int(row[0]) for row in samples]==list(range(1,18))
    cases={s:(u,v,b) for s,u,v,b in camera['cases']}
    vals=','.join(str(camera[k]) for k in ('D','S','C','F','cx','cy','scale'))
    code=[f'local D,S,C,F,cx,cy,scale,x0,y0,facing={vals},{x0},{y0},{facing}',(old/'edge/mock.lua').read_text(encoding='utf8'),"local pointer=require 'pointer'","local samples={"]
    for (n,x,y,u,v,ok,part),label in zip(samples,labels):
        px,py,expected=cases[label]
        assert math.dist(camera['floor'](px,py),(int(x),int(y)))<.75
        code.append(f"{{'{label}',{x},{y},{u},{v},{str(expected).lower()}}},")
    code.append('}')
    code.append("local defaultDistance=require('camera_store').default().distance")
    code.append(r"""
local function game(p)
    local u,v=camera(p)
    return 1272+(u-cx)*700.5/cy,700.5-(v-cy)*700.5/cy
end
local passed,good=0,0
for _,row in ipairs(samples) do
    local label,x,y,u,v,expect=table.unpack(row)
    y3.game.world_pos_to_camera_pos=function(p)
        if p.x==x and p.y==y and p.z==0 then return u,v end
        return game(p)
    end
    local hit,part=pointer.hit(unit,make(x,y),nil,scale)
    assert(hit==expect,'old sample '..label..' got '..part)
    if hit then good=good+1 end
    passed=passed+1
end
assert(good==10 and passed==17)
print('PASS Demo01 logged pixels, 10 hits and 7 misses using candidate pointer')
-- Intersect the old rays with the claw plane. Project these 17 physical
-- points from the new distance to simulate the ground coordinates of a click.
local baseD=D
for _,newDistance in ipairs({2100,defaultDistance,4200}) do
for _,v in ipairs({{-260,105,0,0},{350,0,0,0},{3500,3300,3040,3220},{-3400,-3200,-3200,-3040}}) do
    local fx,fy,sx,sy=table.unpack(v)
    unit.origin=make(x0+sx,y0+sy)
    D=newDistance
    y3.game.world_pos_to_camera_pos=function(p)return camera(make(p.x-fx,p.y-fy,p.z))end
    local success=0
    for _,row in ipairs(samples) do
        local label,x,y,u,v,expect=table.unpack(row)
        local z=72*scale
        -- Camera aimed at origin, eye on world +Y towards -Y for projection in mock.lua
        local t=z/(baseD*S)
        local rx,ry=x*(1-t)+sx,y*(1-t)+t*baseD*C+sy
        local q=z/(D*S)
        local gx,gy=(rx-q*fx)/(1-q),(ry-q*(fy+D*C))/(1-q)
        local a,b=y3.game.world_pos_to_camera_pos(make(gx,gy))
        local c,d=y3.game.world_pos_to_camera_pos(make(rx,ry,z))
        assert(math.abs(a-c)<1e-5 and math.abs(b-d)<1e-5)
        assert(a>0 and a<2*cx and b>0 and b<2*cy)
        local hit,part=pointer.hit(unit,make(gx,gy),nil,scale)
        if hit~=expect then print('MISS',fx,fy,label,part) else success=success+1 end
    end
    assert(pointer.hit(unit,unit.origin,nil,scale),'center')
    print('Distance',D,'camera',fx,fy,'projected labels',success,17,'body true')
    assert(success==17)
end
end
""")
    out=subprocess.run([lua,'-'],cwd=project/SCRIPT,input='\n'.join(code).encode(),stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    print(out.stdout.decode('utf8'))
    (A/'replay.txt').write_bytes(out.stdout)
    out.check_returncode()

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('project',type=Path,nargs='?',default=DEMO/'Abyss0322')
    replay(parser.parse_args().project.resolve())
