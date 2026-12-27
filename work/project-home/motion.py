"""Interactive viewport. Input and Tk stay on the UI thread."""
import math
from concurrent.futures import ThreadPoolExecutor
from threading import Event
from time import perf_counter
from collections import OrderedDict
from PIL import Image, ImageDraw
import studio_view as v

try:
    import cv2
    import numpy as np
except ImportError:
    cv2 = None

# Keep only the last requested refinement; a long wheel gesture never queues frames.
_worker = ThreadPoolExecutor(max_workers=1, thread_name_prefix='board-detail')


def background(w,h,z,ox,oy):
    """World-space grid. Fade alternating points in before doubling the density."""
    period = 32*z
    while period < 18: period *= 2
    while period >= 36: period /= 2
    a = (period-18)/18
    img=Image.new('RGB',(w,h),v.BG)
    d=ImageDraw.Draw(img)
    faint=tuple(round(b-(b-f)*a) for b,f in zip((243,246,250),(209,222,237)))
    for offx,offy in ((0,0),(1,0),(0,1),(1,1)):
        delta=2*period
        xs=[round((ox+offx*period)%delta+i*delta) for i in range(int(w/delta)+1)]
        ys=[round((oy+offy*period)%delta+i*delta) for i in range(int(h/delta)+1)]
        d.point([(x,y) for y in ys for x in xs],fill=faint if offx or offy else '#d1deed')
    return img


def _detail(view,stop):
    # Plain data snapshot, no Tcl references or persistence objects.
    view.stop_render=stop
    return view.render()


def zoom_curve(t, incoming, ease):
    """Distance and velocity on [0,1]. Equal area for every entry speed.

    Ramp to cruise velocity, coast, then brake to zero. Retargeting reuses
    the current log-scale velocity instead of replaying a start from rest.
    """
    ramp = .18
    brake = .27 + .48*ease
    cruise = (1 - .5*ramp*incoming)/(1 - .5*(ramp+brake))
    if t < ramp:
        speed = incoming + (cruise-incoming)*t/ramp
        return .5*t*(incoming+speed), speed
    left = 1-t
    if left < brake:
        speed = cruise*left/brake
        return 1 - .5*left*speed, speed
    return 1 - cruise*(left-.5*brake), cruise


class Motion:
    velocity=0.

    tick=None
    polish=None
    cancel_job=None
    quick=False
    animation=None

    def camera(self):
        return self.z,self.ox,self.oy

    def cancel_timer(self,key):
        handle=getattr(self,key,None)
        if handle and self.root:
            self.root.after_cancel(handle)
        setattr(self,key,None)

    def cancel_detail(self):
        self.cancel_timer('polish')
        if self.cancel_job:
            self.cancel_job.set()
            self.cancel_job=None

    def interrupt(self):
        if self.animation:
            self.cancel_timer('tick')
            self.animation=None
            self.save(later=True)
            self.settle()

    def wheel(self,e):
        if not e.delta or self.drag and self.drag[4]:return
        power=max(-16,min(16,e.delta/120*self.tune.sensitivity))
        self.zoomat((1+self.tune.step/100)**power,e.x,e.y)

    def zoomat(self,f,x=None,y=None):
        if x is None:x,y=self.width/2,self.height/2
        start=self.camera()
        base=self.z
        if self.animation:
            previous=self.animation[1][0]
            if self.animation[-1] and (previous-self.z)*(f-1)>0:
                base=previous
        z=max(.001,min(2.8,base*f))
        target=(z,x-(x-self.ox)*z/self.z,y-(y-self.oy)*z/self.z)
        self.default_camera=False
        self.animate(start,target,self.tune.smooth,True)

    def travel_from(self,start):
        self.animate(start,self.camera(),self.tune.travel,False)

    def animate(self,start,target,duration,zoom):
        # Do not starve the timer during high-rate trackpad bursts.
        repeat=zoom and self.animation and self.animation[-1]
        t0=perf_counter()
        self.last_step=self.last_step if repeat else t0
        self.phase=0.
        seconds=duration/1000
        if zoom and duration:
            delta=math.log(target[0]/start[0])
            # Reserve enough frames for a notch and bound the speed of
            # accumulated input without discarding fine wheel deltas.
            # Avoid trading the faster display path for larger jumps. A
            # regular notch spans ~6 paints; faster bursts share the tail.
            seconds=max(seconds,min(.24,.068+abs(delta)*.40))
            if not repeat or self.velocity*delta<=0:self.velocity=0.
            self.entry=min(2.,self.velocity*seconds/delta) if delta else 0.
        if not repeat or not duration or start==target:self.cancel_timer('tick')
        self.animation=None
        if not self.root:
            self.z,self.ox,self.oy=target
            self.save()
            return
        self.cancel_timer('pending')
        self.cancel_detail()
        self.quick=True
        if duration<=0 or target==start:
            self.z,self.ox,self.oy=target
            self.draw();self.settle();self.save(later=True)
            return
        self.z,self.ox,self.oy=start
        self.animation=(start,target,t0,seconds,zoom)
        if not self.tick:self.tick=self.root.after(1,self.advance)

    def advance(self):
        self.tick=None
        start,target,t0,seconds,zoom=self.animation
        now=perf_counter()
        dt=max(0,now-self.last_step)
        self.last_step=now
        if zoom:
            # Give the first paint a small head start. Avoid catching up
            # several frames at once after an event loop stall.
            if self.phase==0 and self.velocity==0:dt=max(.009,dt)
            dt=min(.017,dt)
        self.phase+=dt/seconds
        t=min(1,self.phase)
        if t>=1-1e-9:
            self.z,self.ox,self.oy=target
            self.animation=None
            self.save(later=True)
            self.settle()
        else:
            if zoom:
                u,speed=zoom_curve(t,self.entry,self.tune.ease)
                self.velocity=speed*math.log(target[0]/start[0])/seconds
            else:u=t*t*(3-2*t)
            z,x,y=start
            zz,xx,yy=target
            self.z=z*(zz/z)**u
            # Using the very same scale ratio for translation fixes the cursor anchor.
            ratio=(self.z-z)/(zz-z) if abs(zz-z)>1e-10 else u
            self.ox=x+(xx-x)*ratio
            self.oy=y+(yy-y)*ratio
        self.cancel_timer('scheduled')
        self.paint()
        if self.animation:
            delay=max(1,round(15.0-(perf_counter()-now)*1000))
            self.tick=self.root.after(delay,self.advance)

    def settle(self):
        if not self.root:return
        self.cancel_detail()
        self.polish=self.root.after(70,self.refine)

    def refine(self):
        self.polish=None
        if self.animation or self.drag and self.drag[4]:return
        view=object.__new__(type(self))
        for name in ('width','height','z','ox','oy','cs','project','bykey','selected',
                     'start','cursor','edge','state','mode','error','hover','undo_stack','redo_stack'):
            setattr(view,name,getattr(self,name))
        view.pos=self.pos.copy()
        view.state={'edges':list(self.state['edges'])}
        view.cache=self.cache.copy()
        view.scaled=OrderedDict()
        self.cancel_job=stop=Event()
        job=_worker.submit(_detail,view,stop)
        def poll():
            if stop.is_set():return
            if not job.done():
                self.polish=self.root.after(14,poll)
                return
            self.polish=None
            self.cancel_job=None
            try:img=job.result()
            except Exception as exc:
                self.error='高清预览失败 · '+str(exc)
                return
            self.cache=view.cache
            # Keep the motion cache warm between adjacent wheel notches.
            self.scaled=view.scaled
            self.quick=False
            self.present(img)
        self.polish=self.root.after(14,poll)

    def preview_tile(self,original,key,size):
        # Identical source, transparent margins and pixel bounds at rest and
        # in motion. Only the interpolation filter changes at idle.
        if not cv2:
            return original.resize(size,Image.Resampling.BILINEAR)
        # One sampling buffer per card. Switching detail replaces the
        # other level instead of evicting unrelated visible cards.
        if key not in self.samples:
            self.samples.pop((key[0],-key[1]),None)
            self.samples[key]=np.asarray(original)
        return Image.fromarray(cv2.resize(self.samples[key],size,interpolation=cv2.INTER_LINEAR))
