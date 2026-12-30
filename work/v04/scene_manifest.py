"""Single allowlist for instrumented local copies. Legacy probes do not count as V0.12 evidence."""
SCENES={'plate':6,'skins':6,'range':6,'visibility':6,'steady':7,'wide':10,'high':1,'fusion':29,'tour':14,'contrast':11,'crowd':20,'hit':7,'drag':5,'model':13,'home':3,'grid':5,'relock':4,'aggro':3,'frontier':11,'native':5,'core':7,'biomes':5,'pan':10,'swing':4,'ecology':None,'insert':6,'bench':1,'rim':8,'living':2,'traverse':8,'sound':1,'tide':13,'world':16,'interaction':12,'loop':37,'natural':None,'contact':11,'stress':19,'lifecycle':19}
LIVE={name+'_scene.lua' for name in SCENES}
LEGACY={'visual.lua','feedback.lua','socket_scene.lua','native_probe.lua','siege_probe.lua'}
ALLOWED=LIVE|LEGACY
FIXED_POINTER=(LIVE-{'rim_scene.lua','loop_scene.lua','traverse_scene.lua'})|{'socket_scene.lua','native_probe.lua','siege_probe.lua'}
HUD_PROBES={'ecology_scene.lua','insert_scene.lua','traverse_scene.lua','loop_scene.lua','natural_scene.lua','lifecycle_scene.lua'}
WATCH_MOVEMENT=LIVE-{'wide_scene.lua','fusion_scene.lua','tour_scene.lua','contrast_scene.lua','crowd_scene.lua','hit_scene.lua','drag_scene.lua','model_scene.lua','home_scene.lua','grid_scene.lua','relock_scene.lua','aggro_scene.lua','frontier_scene.lua','native_scene.lua','core_scene.lua','biomes_scene.lua','pan_scene.lua','swing_scene.lua','interaction_scene.lua'}
