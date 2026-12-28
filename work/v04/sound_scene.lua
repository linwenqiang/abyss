-- 单独验证音频初始化。背景为零，游戏内战斗声道 2、单次 3，当次立即停播。
do
    y3.timer.wait(3,function()
        local p=explorer.hero:get_point()
        local player=explorer.player.handle
        trace('SOUNDPROBE channel=%s bg=%s',tostring(GameAPI.get_battle_volume()),tostring(GameAPI.get_bgm_volume()))
        assert(GameAPI.get_battle_volume()==0 and GameAPI.get_bgm_volume()==0)
        trace('SOUNDPROBE enabled=%s',tostring(GameAPI.get_battle_bgm_state()))
        for _,key in ipairs({100001,112951,112978,100198,129149,100005,100021,100219,100350,100008,100013,99999999}) do
            local ok,value=pcall(GameAPI.audio_key_to_str,key)
            trace('SOUNDKEY id=%s ok=%s value=%s',key,tostring(ok),tostring(value))
        end
        local localPlayer=y3.player.get_local()
        trace('SOUNDPROBE owner=%s local=%s',tostring(explorer.player:get_id()),tostring(localPlayer:get_id()))
        GameAPI.set_battle_music_volume(player,2)
        y3.timer.wait(.4,function()
            trace('SOUNDPROBE gamechannel=%d gain=3',GameAPI.get_battle_volume())
            for _,id in ipairs({100001,112951,112978,100198,129149,100005,100021,100219,100350,100008,100013}) do
                for i=1,4 do
                    local h
                    if i==1 then h=GameAPI.play_3d_sound_for_player(player,id,p.handle,65,0,0,true,false,3)
                    elseif i==2 then h=GameAPI.play_sound_for_player(player,id,false,0,0,3)
                    elseif i==3 then h=GameAPI.play_sound_for_player(player,id,true,0,0,3)
                    else h=GameAPI.follow_object_play_3d_sound_for_player(player,id,explorer.hero.handle,0,0,true,false,0,0,0,3) end
                    trace('SOUNDPROBE id=%d mode=%s handle=%s',id,({'3d','2d','loop','follow'})[i],tostring(h))
                    if h then GameAPI.stop_sound(player,h,true) end
                end
            end
            GameAPI.set_battle_music_volume(player,0)
        end)
        y3.timer.wait(1,function()
            assert(GameAPI.get_bgm_volume()==0 and GameAPI.get_battle_volume()==0)
            GameAPI.open_background_music(player,true)
        end)
        y3.timer.wait(1.5,function()
            trace('SOUNDPROBE async bg=%s battle=%s bgvol=%s battlevol=%s',tostring(GameAPI.get_bgm_state()),tostring(GameAPI.get_battle_bgm_state()),tostring(GameAPI.get_bgm_volume()),tostring(GameAPI.get_battle_volume()))
            assert(GameAPI.get_bgm_volume()==0 and GameAPI.get_battle_volume()==0)
            for _,id in ipairs({100001,112951,100005,129149}) do
                local obj=y3.sound.play(localPlayer,id,{loop=true})
                trace('SOUNDPROBE wrapper=%d result=%s',id,tostring(obj and obj.handle))
                if obj then GameAPI.stop_sound(player,obj.handle,true) end
            end
            GameAPI.open_background_music(player,false)
            privateFrame(1)
        end)
    end)
    y3.timer.wait(7,function() trace('ISOLATED_COMPLETE SOUND') end)
end
