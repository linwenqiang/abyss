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
        model=134268084, scale=1, depth=.48, yaw=90,
        cols=3,rows=1, anchor={x=0,y=0},sizeCm={145.97,102.03,123.61},
    },
    core={
        name='治疗核心',cost=2,max=1,seconds=2,blocks=false,radius=350,heal=4,
        model=134270153,scale=1,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={124.78,83.19,65.39},
    },
    station={
        name='采集站',cost=3,max=3,seconds=2,blocks=true,radius=350,interval=24,
        model=134256945,scale=.35,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={404.65,415.38,295.36},
    },
    tower={
        name='射击塔',cost=4,max=8,seconds=2,blocks=true,radius=650,damage=24,interval=1.5,
        model=134260021,scale=.34,height=.67,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={429.60,347.36,395.13},
    },
    trap={
        name='减速陷阱',cost=1,max=10,seconds=2,blocks=false,radius=150,damage=6,interval=1,slow=.5,
        model=134255334,scale=.25,height=.10,yaw=0,
        cols=2,rows=2,anchor={x=0,y=0},sizeCm={379.76,378.19,214.80},
    },
    burst={
        name='范围塔',cost=5,max=5,seconds=2,blocks=true,radius=500,damage=18,interval=2,splash=220,
        model=134223103,scale=.73,height=.93,yaw=0,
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
return B
