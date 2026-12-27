"""Shared injection point for compatible V0.2 copies."""
def install(sc, lua, inject):
    main = sc/'main.lua'
    mark='    y3.timer.loop(.05,'
    body=inject(main.read_text('utf8'),'    fitWindow(false)','    -- private client')
    main.write_bytes(inject(body,mark,'    do\n'+lua+'\n    end\n'+mark).encode())
