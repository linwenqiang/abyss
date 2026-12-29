-- No credit, crystal, unlock or inventory injection. Only travel and construction time are skipped.
do
    ecology.seed=17
    local pt=y3.point.create
    local function later(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR home %s',err) end
        end)
    end
    local sites={pt(-75,125),pt(75,125),pt(-525,125)}
    local function build(i)
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=sites[i]})
        later(.65,function()
            local w=assert(wall.at(sites[i]))
            if i==1 then
                command('TECH')
                for j=1,3 do command('STUDY'..j);command('STUDY'..j);assert(tech.level[j]==2) end
                trace('HOME research wood=%d ore=%d built=%d',wall.wood(),tech.ore,wall.count())
                later(.4,function() privateFrame(2) end)
            end
            later(1.3,function()
                input.selected='base';wall.select(w);command('FORM'..i)
                assert(w.form==i and tech.ore==0)
                command('HERO')
                if i<3 then build(i+1);return end
                assert(wall.count()==3 and wall.wood()==1)
                trace('HOME forms=3 wood=%d ore=%d',wall.wood(),tech.ore)
                later(.6,function() privateFrame(3) end)
                later(2,function() trace('ISOLATED_COMPLETE HOME') end)
            end)
        end)
    end
    local function harvest(i)
        local n=assert(grove.nodes[i])
        assert(not n.rich)
        local h=explorer.hero
        h:set_point(assert(wall.harvestPoint(h:get_point(),n.p)),false)
        camera.panTo(n.p)
        assert(grove.begin(n,now()))
        local function check()
            if wall.wood()>=34 then
                grove.stop()
                trace('HOME gathered wood=%d ore=%d',wall.wood(),tech.ore)
                assert(wall.wood()==34 and tech.ore==0)
                h:set_point(pt(-260,105),false)
                camera.panTo(pt(-210,125))
                build(1)
            elseif n.left==0 then harvest(i+1)
            else later(.2,check) end
        end
        later(.2,check)
    end
    later(2,function()
        require('camera_panel').show(false)
        local R=require 'debug_registry'
        assert(R.apply('build.instant',true) and R.apply('build.remote',true))
        command('STUDY1')
        assert(tech.level[1]==0 and wall.wood()==8 and tech.ore==0)
        command('G',1)
        harvest(1)
    end)
    later(5,function() privateFrame(1) end)
end
