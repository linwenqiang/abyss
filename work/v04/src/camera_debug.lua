-- 读回分辨率以客户区为准，偏好单独保存，不猜测异步窗口请求已成功。
local R=require 'debug_registry'
local store=require 'camera_store'
local modes={'无边框','窗口化','全屏'}
local requests={'window_mode_full_screen','window_mode','full_screen'}
local sizes={'跟随窗口','1280×720','1920×1080','2560×1440'}
local speeds={'原生','慢','中','快'}
local function index(options,v)
    for i,s in ipairs(options) do if s==v then return i end end
end
return function(player,cam,p,save)
    local defaults=store.default()
    local function register(key,label,order,kind,get,set,extra)
        local d=extra or {}
        d.category,d.id,d.order,d.label,d.kind='镜头与窗口','camera.'..key,order,label,kind
        d.group=order<70 and '自由镜头' or '窗口'
        d.scope=d.scope or '退出保留'
        d.defaultSource='camera_store.default'
        local write=set
        if write then
            set=function(v)
                local ok,saved=write(v)
                if ok==false then return false,'设置未生效' end
                if saved==false then return false,'已应用但未保存 · 仅本次生效' end
                return true
            end
        end
        d.get,d.set=get,set
        if set then d.reset=function() return set(get(defaults)) end end
        R.install(d)
    end
    local function number(key,label,order,lo,hi,step,unit)
        register(key,label,order,'slider',function(t) return (t or p)[key] end,
            function(v) return cam.setOption(key,v) end,{min=lo,max=hi,step=step,unit=unit})
    end
    local function toggle(key,label,order)
        register(key,label,order,'toggle',function(t) return (t or p)[key]==1 end,
            function(v) return cam.setOption(key,v and 1 or 0) end)
    end
    number('distance','重开视距',10,1800,5500,10,'')
    register('currentDistance','当前视距',15,'text',function()
        local current=cam.zoomState()
        return ('%d cm'):format(math.floor((current or p.distance)+.5))
    end,nil,{scope='本局',description='实时缩放指令，滚轮仅调整本局。重开恢复上方视距。'})
    toggle('edge','边缘平移',20)
    register('speed','推边速度',30,'choice',function(t) return speeds[(t or p).speed+1] end,
        function(v) return cam.setOption('speed',index(speeds,v)-1) end,{options=speeds})
    toggle('smooth','自定义档平滑',40)
    number('center_ms','回中时间',50,0,600,50,'毫秒')
    toggle('follow','长按 F1 跟随',60)
    local function resize(i)
        if i==1 then
            y3.ui.set_window_mode(player,requests[p.display])
        else
            local w,h=sizes[i]:match('(%d+)×(%d+)')
            y3.ui.set_screen_resolution(player,tonumber(w),tonumber(h))
        end
    end
    register('display','窗口模式',70,'choice',function(t) return modes[(t or p).display] end,
        function(v)
            local i=index(modes,v)
            y3.ui.set_window_mode(player,requests[i])
            p.display=i
            return true,save('display')
        end,{options=modes})
    register('resolution','分辨率偏好',80,'choice',function(t) return sizes[(t or p).resolution] end,
        function(v)
            local i=index(sizes,v)
            resize(i)
            p.resolution=i
            return true,save('resolution')
        end,{options=sizes})
    register('actual','实际窗口',90,'text',function()
        return ('%d × %d'):format(y3.ui.get_window_width(),y3.ui.get_window_height())
    end)
    if p.display~=1 then y3.ui.set_window_mode(player,requests[p.display]) end
    if p.resolution~=1 then resize(p.resolution) end
end
