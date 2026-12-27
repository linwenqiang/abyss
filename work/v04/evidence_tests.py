"""Reject stale or mismatched ordinal, time, camera and zoom samples before starting a private session."""
from evidence import first_samples,check_telemetry,scene_shots


def reject(fn,*args):
    try:
        fn(*args)
    except (AssertionError,ValueError):
        return
    raise AssertionError(args)


first=['1,0,100,2560,1440','2,1,105,2560,1440','3,1,112,2560,1440','4,2,123,2560,1440']
assert first_samples(first,2)[1]==(2,105)
assert first_samples(['1,1,100,2560,1440'],1)=={1:(1,100)}
for row in ['4,2,123,1920,1080','4,1,123,2560,1440','4,2,111,2560,1440',
            '5,2,123,2560,1440','4,2,123,0,1440','4,0,123,2560,1440']:
    reject(first_samples,[*first[:-1],row],2)
reject(first_samples,['1,2,112,2560,1440'],2)

first='1.20 1000 -50 105 -260 105 42'
log='READY round=1 hero=1000\nP0SHOT 1 '+first
assert scene_shots(log)==[('1',first)]
reject(scene_shots,log+'\nREADY round=2 hero=1133\nP0SHOT 2 '+first)
reject(scene_shots,'P0SHOT 1 '+first)
second='2.60 1000 -30 120 -260 105 42'
check_telemetry('loop',[(1,first),(2,second)],2)
for row in ['2.6',second.replace('1000','0'),second.replace('-260','-30'),second.replace('42','33'),
            second.replace('-30','-3600'),second.replace('2.60','1.20'),second.replace('105','nan')]:
    reject(check_telemetry,'loop',[(1,first),(2,row)],2)
reject(check_telemetry,'loop',[(1,first),(1,second)],2)
print('PASS 9201 2K first sample, contiguous ordinals, actor, monotonic clocks, camera and zoom negatives')
