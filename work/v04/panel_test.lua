local R={}
package.loaded.debug_registry=R
if not package.searchpath('release_notes',package.path) then
    package.loaded.release_notes={'V0.21 · Native-10005','目标  延长防线，观察绕行、破墙与重建。','自由构筑','拆一段再原址重建，检查占地和返木。',
        '波次与怪物','手动刷怪，对照本波剩余与清场结果。','英雄和建筑','调移速、攻击与耐久，对照战斗前后。',
        '镜头与窗口','推边、松开、反向，再试斜推与回中。','恢复','重开保留玩法覆盖。','已知限制','单人开发版。'}
end
local values={['game.first']=1,flag=false,type='甲',distance=100}
local writes=0
local rows={
    {group='来敌设置',id='game.first',label='首波数量',kind='number',min=1,max=30,step=1,unit='只',when='下次生成',reset=true},
    {group='来敌设置',id='flag',label='无限波',kind='toggle',reset=true},
    {group='来敌设置',id='type',label='类型',kind='choice',options={'甲','乙'}},
    {group='来敌设置',id='distance',label='视距',kind='slider',min=100,max=5500,step=100},
}
function R.list(cat)
    if cat=='建筑' then
        local list={{group='耐久',id='hp',label='当前耐久',kind='number',min=1,max=100,step=1}}
        for i=1,20 do list[#list+1]={group='耐久',id='row'..i,label='长列表'..i,kind='text'} end
        return list
    end
    return rows
end
function R.categories() return {'对局','英雄','怪物','建筑','镜头与窗口'} end
function R.read(id) return values[id] end
function R.enabled(id) if id=='hp' then return false,'请先选中建筑' end return true end
function R.pending() end
function R.apply(id,v) writes=writes+1;values[id]=v;return true,v end
function R.reset(id) values[id]=1;return true end
function R.resetCategory(cat) values.flag=false;return true end
-- 检查实际提交给绘制器的图层，不复制面板的排版算法。
local V=require 'panel_view'
local draw=V.draw
local last,frame
function V.draw(view)
    local layers,hits,h=draw(view)
    last,frame=layers,h
    for _,l in ipairs(layers) do
        assert(l.x>=0 and l.y>=0 and l.w>0 and l.h>0 and l.x+l.w<=534 and l.y+l.h<=h,'out of frame')
    end
    for i,a in ipairs(hits) do
        local painted=false
        for _,l in ipairs(layers) do
            if l==a then painted=true end
        end
        assert(painted,'hit without visual')
        for j=1,i-1 do
            local b=hits[j]
            assert(a.x+a.w<=b.x or a.y+a.h<=b.y or b.x+b.w<=a.x or b.y+b.h<=a.y,a.id..' overlaps '..b.id)
        end
    end
    return layers,hits,h
end
local function snapshot(name)
    if ww~=1672 then return end
    local out=assert(io.open(arg[6]..'/'..name..'.tsv','w'))
    out:write('frame\tx\ty\tw\th\tcolor\talpha\ttext\tsize\talign\thit\n')
    for _,l in ipairs(last) do
        out:write(table.concat({frame,l.x,l.y,l.w,l.h,('%06x'):format(l.color),l.alpha,l.str or '',l.size or '',l.align or '',l.id or ''},'\t'),'\n')
    end
    out:close()
end
local p=require 'camera_panel'
local mode,category,mx,my
local function mouse() return mx,my end
p.build({},function() end,mouse,function() return ww,wh end,'open','建筑',
    function(m,c) mode,category=m,c end)
local bg=uiPool.CommandHUD._children[1]
local s=math.min(ww/1672,wh/941)
local unit=1080/wh
local function see(t)
    for _,n in ipairs(bg._children) do
        if n._vis and n._text:find(t,1,true) then return n end
    end
end
local function point(x,y)
    mx,my=(bg._x/unit+x*s)/ww,(bg._y/unit+bg._h/unit-y*s)/wh
    p.step(mx,my,ww,wh)
end
local function click(x,y)
    point(x,y)
    bg._events['左键-按下']()
    bg._events['左键-抬起']()
    nowTime=nowTime+.2
end
assert(not p.open and not p.collapsed and not bg._vis and not p.bounds())
p.toggle()
snapshot('05')
assert(p.open and see('请先选中建筑'),'initial preference or disabled reason')
assert(math.abs(bg._w/unit-534*s)<1 and math.abs(bg._x/unit-224*s)<1)
assert((1080-bg._y)/unit < wh-(941-695)*s,'dock overlap')
for i=1,30 do p.scroll(1) end
assert(see('长列表20'))
click(52,135)
snapshot('01')
assert(category=='对局' and see('首波数量'))
click(499,26)
snapshot('02')
local exits=0
package.loaded.quit={request=function() exits=exits+1 end}
assert(see('关闭游戏'))
click(400,80)
assert(see('确认关闭') and exits==0)
assert(p.cancel() and see('关闭游戏'))
click(400,80)
nowTime=nowTime+4
click(400,80)
assert(exits==0)
click(400,80)
assert(exits==1)
assert(mode=='fold' and not see('首波数量') and math.abs(bg._h/unit-114*s)<1)
click(400,26)
snapshot('06')
assert(see('返回调试') and not see('恢复本类') and see('V0.21 · Native-10005'))
click(400,26)
assert(see('首波数量'))

click(320,232)
snapshot('03')
assert(p.typing() and see('Esc 取消'))
p.key('KEY_0');p.key('ENTER')
snapshot('04')
assert(see('仍为 1只') and writes==0,'invalid submission')
p.key('KEY_1');p.key('NUM_0');p.key('NUM_ENTER')
assert(values['game.first']==10 and not p.typing() and see('首波 10 只'))
click(320,232);p.key('KEY_9');p.cancel()
assert(values['game.first']==10 and not p.typing())
click(320,232);point(-10,290)
assert(not p.typing() and not p.blocked(mx,my,ww,wh))
click(394,232)
assert(values['game.first']==11)
click(490,232)
assert(values['game.first']==1)
click(400,290)
assert(values.flag)
click(444,561)
assert(not values.flag)
click(400,342)
assert(see('乙'))
click(400,435)
assert(values.type=='乙')
local before=writes
point(25,437)
bg._events['左键-按下']()
point(-100,439)
assert(p.captured and p.blocked(mx,my,ww,wh))
p.release()
assert(values.distance==100 and not p.captured)
before=writes
point(25,437)
bg._events['左键-按下']()
point(509,439)
assert(values.distance==5500 and writes>before)
before=writes
p.release()
assert(values.distance==5500 and writes==before)
p.toggle()
assert(mode=='hidden' and not bg._vis)
p.toggle()
assert(mode=='open' and bg._vis)
assert(p.focus('game.first') and p.typing())
p.toggle()
assert(not p.typing())
p.toggle()
assert(p.locate('type') and not p.locate('unknown'))


rows[1]={group='来敌设置',id='period',label='攻击间隔',kind='number',min=.2,max=10,step=.1,unit='秒'}
values.period=1.35/.65
p.show(true,'对局')
click(394,232)
assert(math.abs(values.period-2.2)<1e-6,'native period must snap to the step grid')

local pending=12
function R.pending(id) if id=='game.first' then return pending end end
rows[1]={group='来敌设置',id='game.first',label='首波数量',kind='number',min=1,max=30,step=1,unit='只',when='下次生成'}
p.paint()
assert(see('实值 1') and see('首波 12 只'))
click(394,232)
assert(values['game.first']==13)
function R.categories() return {'对局','英雄','怪物','建筑','镜头与窗口','临时系统'} end
local list=R.list
function R.list(cat)
    if cat=='临时系统' then
        return {{id='trial',group='临时组',kind='action',label='演示动作'}}
    end
    return list(cat)
end
p.paint()
click(505,137)
click(461,137)
assert(see('演示动作') and category=='临时系统')
click(394,232)
assert(writes==before+3)
function R.categories() return {'对局','英雄','怪物','建筑','镜头与窗口'} end
p.paint()
assert(not see('演示动作') and see('首波数量'),'unregistered category stayed open')
-- 合并后再跑跨模块验证，使用真实注册表而非固定控件夹具。
if package.searchpath('debug_registry',package.path) then
    package.loaded.debug_registry=nil
    package.loaded.camera_panel=nil
    package.loaded.panel_view=nil
    local real=require 'debug_registry'
    local v=-2
    assert(real.register{id='x',category='对局',label='指定坐标',kind='number',
        min=-3500,max=3500,step=1,get=function() return v end,set=function(n) v=n end,reset=function() v=-2 end})
    assert(real.register{id='broken',category='对局',label='异常项',kind='text',
        order=1,get=function() error('test') end})
    p=require 'camera_panel'
    p.build({},function() end,mouse,function() return ww,wh end,'open','对局')
    assert(not p.open and not p.collapsed);p.toggle()
    bg=uiPool.CommandHUD._children[2]
    assert(see('该项运行失败') and p.focus('x'))
    p.key('MINUS');p.key('KEY_5');p.key('ENTER')
    assert(v==-5)
    click(488,235)
    assert(v==-2)
    print('registry integration OK')
end
local x,y,w,h=p.bounds()
assert(x+w<ww/s-420)
point(60,28)
bg._events['左键-按下']()
assert(p.captured)
bg._events['右键-按下']()
assert(p.captured and p.blocked(.99,.01,ww,wh))
p.step(1,0,ww,wh)
local rx,ry=p.bounds()
assert(math.abs(rx+w+6-ww/s)<.01 and math.abs(ry-6)<.01)
p.step(0,1,ww,wh)
local lx,ly=p.bounds()
assert(math.abs(lx-6)<.01 and math.abs(ly+h+6-wh/s)<.01)
mx,my=.5,.5
p.release()
nowTime=nowTime+.2
assert(not p.captured and p.blocked(.5,.5,ww,wh) and not p.blocked(.05,.95,ww,wh))
p.toggle()
assert(not p.bounds() and not p.collapsed and not bg._vis)
print('F8',ww,wh,'six states + layout + controls OK')

rows[1].unit={}
local layers,hits=draw{category='对局',first=1,names=R.categories()}
local reason,neighbor=false,false
for _,l in ipairs(layers) do
    if l.str and l.str:find('显示失败 · 单位必须是文字') then reason=true end
    if l.str=='无限波' then neighbor=true end
end
for _,l in ipairs(hits) do assert(l.d~=rows[1]) end
assert(reason and neighbor)
print('PASS broken row isolation')
