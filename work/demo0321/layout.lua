    title=text(bg,'',134,649,242,23,255,218,143)
    text(button(332,649,130,44,M.close),'F7 收起',65,22,124,21)
    summary=text(bg,'',210,603,390,18,217,232,240)
    for i,item in ipairs(items) do
        local cy=545-(i-1)*82
        text(bg,item[2],132,cy+14,218,19,nil,nil,nil,'左')
        text(bg,item[3],132,cy-13,218,17,191,213,225,'左')
        local function choice(cx,bw,label,value)
            local btn=button(cx,cy,bw,54,function() change(i,value) end)
            return {bg=btn,name=label,label=text(btn,label,bw/2,27,bw-2,18)}
        end
        rows[i]={yes=choice(282,68,'通过','1'),no=choice(364,84,'未通过','2')}
    end
    text(bg,'点选即记录，再点已选项可撤销',210,87,388,17,193,219,236)
    status=text(bg,'',124,43,226,18)
    text(button(326,43,148,44,function() change() end),'重置结果',74,22,140,19)
    local ok,record,damaged=pcall(latest)
    if not ok then record=nil end
    loadedSeq=ok and (record and record.seq or 0) or nil
    for i=1,#items do
        marks[i]=record and record.flags:sub(i,i) or '0'
        evidence[i]=record and record.details[i] or '-'
    end
    paint(not ok and '读取失败 · 仅本局有效'
        or damaged and (record and '已恢复有效记录' or '记录损坏 · 已忽略')
        or record and '已读取 · 重开保留' or '本机保存 · 重开保留')
    M.toggle()
end
return M
