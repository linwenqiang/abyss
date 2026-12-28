import unittest,math
from accept import HERE,load,inspect_plan,POOL,EXTRA


class LiveChecks(unittest.TestCase):
    def setUp(self):
        self.plan=load(HERE/'intent.json')
        self.data=self.plan['tracks']['live']=dict(damage=[[0,600,525,0],[1,2400,2320,0],[1,2320,2160,1]],
            particles=[105630,105180,101734],contact=[381,0,50],hz=30,crowd=list(range(30)),
            frames=list(range(1,11)),leads=[1200]*8,yaw=-math.pi/2,
            walls=[[90,90,470,0,910,0],[-90,-90,-470,0,-910,0],
                   [180,-180,0,-470,0,-910],[0,0,0,470,0,910]])
        for w in self.data['walls']:w.append(330)

    def failures(self):
        return [x['plugin'] for x in inspect_plan(self.plan,POOL+EXTRA)['failures']]

    def test_good(self):
        self.assertEqual(self.failures(),[])

    def test_native_zero(self):
        self.data['walls'][0][-1]=0
        self.assertEqual(self.failures(),['native-body'])

    def test_bad_mesh_even_if_facing_ok(self):
        self.data['yaw']=0
        self.assertEqual(self.failures(),['mesh-axis'])

    def test_bad_wall(self):
        self.data['walls'][0][1]=75
        self.assertEqual(self.failures(),['mesh-axis'])

    def test_missing_bonus(self):
        self.data['damage'].pop()
        self.assertEqual(self.failures(),['combat-receipts'])

    def test_gap(self):
        self.data['frames'].pop()
        self.assertEqual(self.failures(),['paired-hud'])

    def test_rate(self):
        self.data['hz']=20
        self.assertEqual(self.failures(),['tick-budget'])
