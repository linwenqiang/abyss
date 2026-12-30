"""Compare executed 9901 and candidate wall queries on the same generated cases."""
from run import *
from verify_9804 import lua
def extract(s,name):
    a=s[s.index("local function xy("):s.index("local function live(")]
    b=s[s.index("local function gap"):s.index("function M.valid(")]
    c=s[s.index("local function crosses("):s.index("-- 每次布局变化后")]
    return f'local {name}=(function()\n'+a+b+c+'\nreturn {clear=clear,room=room}\nend)()\n'
baseline=subprocess.check_output(['git','show','c8be32f:work/v04/src/wall.lua'],cwd=here).decode()
program=extract(baseline,'old')+extract((here/'src/wall.lua').read_text('utf8'),'new')+"""
math.randomseed(10001)
local r=math.random
local count=0
local function p(x,y)
    return {x=x,y=y,get_x=function(s) count=count+1 return s.x end,get_y=function(s) count=count+1 return s.y end}
end
local callsA,callsB=0,0
for i=1,100000 do
    local w={parts={}}
    for j=1,r(0,8) do
        w.parts[j]={x=r(-500,500),y=r(-500,500),hx=r(1,110),hy=r(1,110)}
    end
    local a=p(r(-500,500),r(-500,500))
    local b=p(r(-500,500),r(-500,500))
    local pad=({0,34,48,55,68})[r(1,5)]
    if i%3==0 then b.x=a.x end
    if i%5==0 then b.y=a.y end
    if i%7==0 and w.parts[1] then
        local k=w.parts[1]
        a.x=k.x+k.hx+pad
        b.x=a.x+(i%2==0 and 0 or .000001)
    end
    local skip=i%2==0 and w.parts[1]
    count=0
    local ok,d=old.clear(w,a,b,pad,skip),old.room(w,a)
    callsA=callsA+count
    count=0
    assert(new.clear(w,a,b,pad,skip)==ok and new.room(w,a)==d,i)
    callsB=callsB+count
end
assert(callsB<callsA)
print('PASS cases=100000 oldReads='..callsA..' newReads='..callsB)
"""
r=subprocess.check_output([lua,'-'],input=program.encode(),cwd=here)
print(r.decode())
(report/'geometry.log').write_bytes(r)