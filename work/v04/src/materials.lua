-- 一局一个账户。订单和实例各自只能结算一次，零实付也须登记。
return function(initial)
    local orders, recovered = {}, {}
    local account = { balance=initial, entries={} }
    local function post(reason,id,delta)
        account.balance=account.balance+delta
        table.insert(account.entries,{reason=reason,id=id,delta=delta,balance=account.balance})
    end
    function account.credit(amount,reason)
        post(reason or '采集',nil,amount)
    end
    function account.reserve(id,amount)
        if orders[id] or amount<0 or account.balance<amount then return false end
        orders[id]={amount=amount,state='预扣'}
        post('预扣',id,-amount)
        return true
    end
    function account.finish(id,commit)
        local order=orders[id]
        if not order or order.state~='预扣' then return false end
        order.state=commit and '提交' or '撤销'
        post(order.state,id,commit and 0 or order.amount)
        return true
    end
    function account.recover(w,amount)
        if recovered[w.id] or w.account~=account then return false end
        recovered[w.id]=true
        post('回收',w.id,amount)
        return true
    end
    return account
end
