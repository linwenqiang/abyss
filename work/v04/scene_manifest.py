"""Single allowlist for instrumented local copies. Legacy probes do not count as V0.12 evidence."""
SCENES={'sound':1,'tide':12,'world':16,'interaction':12,'loop':37,'natural':None,'contact':11,'stress':19,'lifecycle':19}
LIVE={name+'_scene.lua' for name in SCENES}
LEGACY={'visual.lua','feedback.lua','socket_scene.lua','native_probe.lua','siege_probe.lua'}
ALLOWED=LIVE|LEGACY
FIXED_POINTER=(LIVE-{'loop_scene.lua'})|{'socket_scene.lua','native_probe.lua','siege_probe.lua'}
HUD_PROBES={'loop_scene.lua','natural_scene.lua','lifecycle_scene.lua'}
WATCH_MOVEMENT=LIVE-{'interaction_scene.lua'}
