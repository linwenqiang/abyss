-- 场景单位为厘米。以地面格心为锚点，格数、朝向和模型原点共同定义一次落位。
-- sizeCm 按 editor_table/model/<id>.json 的 box 计算，顺序为本地横宽、纵深、高。
-- C 暂借同版零碰撞普通单位作载体，运行时替换外观，阻挡单独写入地面格。
local B = {
    initialWood=5, cell=50, limit=3500, free=false, instant=false,
    carrier=520020, sourceHalf=75,
    actorGap=85, entryGap=180, standGap=160,
    arriveRange=45, interruptRange=55,
    wall={
        name='藤木墙',cost=1,max=20,seconds=2,blocks=true,rotate=true,radius=0,
        model=134268084, scale=1, depth=.48, height=1.12, yaw=90,
        cols=3,rows=1, anchor={x=0,y=0},sizeCm={145.97,102.03,123.61},
    },
    core={
        name='治疗核心',cost=2,max=1,seconds=2,blocks=false,radius=350,heal=4,
        model=134270153,scale=1.18,height=1.65,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={124.78,83.19,65.39},
    },
    station={
        name='采集站',cost=3,max=3,seconds=2,blocks=true,radius=350,interval=24,
        model=134256945,scale=.36,height=.51,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={404.65,415.38,295.36},
    },
    tower={
        name='射击塔',cost=4,max=8,seconds=2,blocks=true,radius=650,damage=24,interval=1.5,
        model=134260021,scale=.35,height=.73,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={429.60,347.36,395.13},
    },
    trap={
        name='减速陷阱',cost=1,max=10,seconds=2,blocks=false,radius=150,damage=6,interval=1,slow=.5,
        model=134255334,scale=.26,height=.17,yaw=0,
        cols=2,rows=2,anchor={x=0,y=0},sizeCm={379.76,378.19,214.80},
    },
    burst={
        name='范围塔',cost=5,max=5,seconds=2,blocks=true,radius=500,damage=18,interval=2,splash=220,
        model=134223103,scale=.73,height=1.06,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={203.72,201.22,206.89},
    },
}

-- 奇数格中心为格心，偶数格中心在格线上。旋转后占地、原点和朝向一起变化。
function B.pose(kind,x,y,yaw)
    local spec=assert(B[kind])
    yaw=spec.rotate and (yaw==0 and 0 or 90) or spec.yaw
    local cols,rows=spec.cols,spec.rows
    local ox,oy=spec.anchor.x,spec.anchor.y
    if yaw==90 then cols,rows=rows,cols; ox,oy=-oy,ox end
    local function snap(v,n)
        local shift=n%2==1 and B.cell//2 or 0
        return math.floor((v-shift)/B.cell+.5)*B.cell+shift
    end
    x,y=snap(x,cols),snap(y,rows)
    local w={kind=kind,spec=spec,x=x,y=y,hx=cols*B.cell//2,hy=rows*B.cell//2,
        mx=x+ox,my=y+oy,yaw=yaw,cells={}}
    for i=1,cols do for j=1,rows do
        w.cells[#w.cells+1]=y3.point.create(x-w.hx+i*B.cell-B.cell//2,y-w.hy+j*B.cell-B.cell//2)
    end end
    return w
end
-- 单人时将高处的投影折回地面，适应镜头平移。同步命令只用固定俯角 56°。
local function project(x,y,h)
    if not y3.sync or not y3.sync.isSingleMode() then return end
    local pos=y3.game.world_pos_to_camera_pos
    local point=y3.point.create
    local x0,y0=pos(point(x,y,0))
    local xx,yx=pos(point(x+100,y,0))
    local xy,yy=pos(point(x,y+100,0))
    local px,py=pos(point(x,y,h))
    xx,yx,xy,yy,px,py=xx-x0,yx-y0,xy-x0,yy-y0,px-x0,py-y0
    local det=xx*yy-xy*yx
    if math.abs(det)>.001 then return 100*(px*yy-py*xy)/det,100*(py*xx-px*yx)/det end
end
function B.topOffset(x,y,h)
    local ok,dx,dy=pcall(project,x,y,h)
    if ok and dx and dx*dx+dy*dy<4*h*h then return dx,dy end
    return 0,h*.675
end
return B
