"""Deterministic checks for the wheel trajectory, including interrupted steps."""
import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch

from motion import Motion, zoom_curve


class Camera(Motion):
    def __init__(self):
        self.z,self.ox,self.oy=1.,53.,-67.
        self.root=Mock()
        self.drag=None
        self.tune=SimpleNamespace(step=4,sensitivity=1.45,smooth=40,ease=.1)
        self.paint=self.draw=self.save=self.settle=Mock()


class WheelTests(unittest.TestCase):
    def test_ramps(self):
        for ease in (0,.1,.5,1):
            for entry in (0,.7,1.2,2):
                curve=[zoom_curve(i/500,entry,ease) for i in range(501)]
                self.assertEqual(curve[0],(0,entry))
                self.assertEqual(curve[-1],(1,0))
                for (p,v),(q,w) in zip(curve,curve[1:]):
                    self.assertGreater(q,p)
                    self.assertAlmostEqual((q-p)*500,(v+w)/2,places=6)

    @patch('motion.perf_counter')
    def test_burst_and_immediate_reversal(self,clock):
        a=Camera()
        x,y=1467,403
        anchor=(x-a.ox,y-a.oy)
        clock.return_value=100.
        for _ in range(8):
            a.zoomat(1.04,x,y)
            before=a.z
            clock.return_value+=.016
            a.advance()
            self.assertGreater(a.z,before)
            self.assertAlmostEqual(a.animation[1][0],1.04**(_+1))
        last=a.z
        a.zoomat(.96,x,y)
        self.assertEqual(a.entry,0.)
        for _ in range(25):
            if not a.animation:break
            before=a.z
            clock.return_value+=.016
            a.advance()
            self.assertLess(a.z,before)
            self.assertAlmostEqual(a.ox+a.z*anchor[0],x)
            self.assertAlmostEqual(a.oy+a.z*anchor[1],y)
        self.assertIsNone(a.animation)
        self.assertAlmostEqual(a.z,last*.96)

    @patch('motion.perf_counter')
    def test_fractional_wheel_retarget_and_delayed_tick(self,clock):
        a=Camera()
        clock.return_value=1.
        for i in range(120):
            clock.return_value+=.001
            a.wheel(SimpleNamespace(delta=1,x=501,y=214))
            if i%16==15:a.advance()
        self.assertGreater(a.z,1)
        goal=1.04**1.45
        self.assertAlmostEqual(a.animation[1][0],goal)
        clock.return_value+=.120
        a.advance()
        self.assertLess(a.z,goal)
        for _ in range(40):
            if not a.animation:break
            clock.return_value+=.016
            a.advance()
        self.assertEqual(a.animation,None)
        self.assertAlmostEqual(a.z,goal)
        a.tune.smooth=0
        a.zoomat(.93,501,214)
        self.assertIsNone(a.animation)
        self.assertAlmostEqual(a.z,goal*.93)

