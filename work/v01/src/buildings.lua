-- 场景单位为厘米。以地面格心为锚点，格数、朝向和模型原点共同定义一次落位。
-- sizeCm 按 editor_table/model/<id>.json 的 box 计算，顺序为本地横宽、纵深、高。
-- 展示模型使用资源的原生 size=1、yaw=0，换资源时连同 editormodel 一起核对。
local B = {
    initialWood=5, cell=50, limit=3500,
    actorGap=85, entryGap=180, snapRange=125, standGap=160,
    arriveRange=45, interruptRange=55,
    wall={
        name='藤木墙',cost=1,max=5,seconds=2,blocks=true,extend=true,
        unit=520002, model=134268084, scale=1, yaw=90,
        cols=3,rows=3, anchor={x=0,y=0},sizeCm={145.97,102.03,123.61},
    },
    core={
        name='治疗核心',cost=2,max=1,seconds=2,blocks=false,radius=350,heal=4,
        model=134270153,scale=1,yaw=0,
        cols=3,rows=3,anchor={x=0,y=0},sizeCm={124.78,83.19,65.39},
    },
}

-- 奇数格中心为格心，偶数格中心在格线上。旋转后占地、原点和朝向一起变化。
function B.pose(kind,x,y,yaw)
    local spec=assert(B[kind])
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
