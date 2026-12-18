from pathlib import Path
w=Path(__file__).resolve().parent
o=w.parent/'v011'
s=(o/'compare.lua').read_text(encoding='utf8').replace('    changeTime(30)\n    start(n)',"""    assert(view.stage=='ready')
    pressKey('KEY_'..n)
    assert(view.info.total==n)
    assert(require('tune').delay()==0)
    advance(35)
    assert(#monsters()==0 and view.stage=='ready')""")
a=s.index('        for i,t')
b=s.index("        assert(has('◇ 起点'))")
s=s[:a]+"""        pressKey('B')
        pressKey('Q')
        if kind=='horizontal' then pressKey('T') end
        for i,t in ipairs({0,150,-150,300,-300}) do
            local x=325+(kind=='horizontal' and t or 0)
            local y=(kind=='off' and 925 or 125)+(kind~='horizontal' and t or 0)
            assert(view.build=='preview' and wall.yaw()==(kind=='horizontal' and 0 or 90))
            place(x,y)
            arrive()
            advance(2.25)
            assert(wall.count()==i and wall.wood()==5-i)
        end
        assert(not view.build)
"""+s[b:]
s=s[:s.index('    to(started')]+"""    assert(view.stage=='ready' and #monsters()==0)
    local enter=now
    key('SPACE')
    advance(.01)
"""+s[s.index('    local group=monsters()'):]
s=s.replace('    local enter=now\n    local strikes','    local strikes').replace("ipairs({1,3})","ipairs({1,2,3,4,5})")
s=s.replace("    assert(v.first>open.first+.3 and v.first>a.first+.1 and v.down>open.down+.2)","    assert(v.first>open.first+.3 and v.first>a.first+.1)\n    if n<=3 then assert(v.down>open.down+.2) end")
s=s.replace("PASS eight","PASS twenty")
(w/'compare.lua').write_text(s,encoding='utf8')
s=(o/'compare.py').read_text(encoding='utf8').replace("w/'qa","w/'verify").replace("d=EXTRACT/SCRIPT","d=EXTRACT/SCRIPT if '--release' in sys.argv else w.parent/'v011/unzip/Y3-Abyss-Demo0331/Abyss0331'/SCRIPT\n    search=d if '--release' in sys.argv else w/'src'").replace("d/'main.lua',str(d/","search/'main.lua',str(search/")
(w/'compare.py').write_text(s,encoding='utf8')
