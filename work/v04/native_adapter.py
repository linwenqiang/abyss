def simulate(adapter):
    return adapter.replace("function u:get_attr(k) return self._attrs[k] or 0 end", '''
    function u:add_attr(k,v) self.bonus=self.bonus or {};self.bonus[k]=(self.bonus[k] or 0)+v end
    function u:mover_line(d)
        local a=math.rad(d.angle)
        self:set_point(makePt(self:get_point():get_x()+d.distance*math.cos(a),self:get_point():get_y()+d.distance*math.sin(a)))
    end
    function u:get_attr(k,mode) return (self._attrs[k] or 0)+(mode=='基础' and 0 or self.bonus and self.bonus[k] or 0) end
''')
