def current_camera(adapter):
    # Keep the v02 fixture immutable. Only adapt the expected default, never the driver.
    old = "assertEq(camStore.default().distance, 4200, 'default camera distance must be 4200')"
    assert adapter.count(old)==1
    return adapter.replace(old, old.replace('4200','5500')).replace('default=4200','default=5500')


def simulate(adapter):
    return current_camera(adapter).replace("function u:get_attr(k) return self._attrs[k] or 0 end", '''
    function u:add_attr(k,v) self.bonus=self.bonus or {};self.bonus[k]=(self.bonus[k] or 0)+v end
    function u:mover_line(d)
        local a=math.rad(d.angle)
        self:set_point(makePt(self:get_point():get_x()+d.distance*math.cos(a),self:get_point():get_y()+d.distance*math.sin(a)))
    end
    function u:get_attr(k,mode) return (self._attrs[k] or 0)+(mode=='基础' and 0 or self.bonus and self.bonus[k] or 0) end
''')
