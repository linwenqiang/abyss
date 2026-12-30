"""Supply ABYSS_EEL_SOURCE or restore the pinned Native-9704 build input."""
import os
from pathlib import Path
import shutil
import tempfile
import unittest

import numpy as np
from anim_tracks import Clip, audit, pack, unpack
from test_support.eel_motion import rebuild
from checks import animation


class AnimationTests(unittest.TestCase):
    def test_quaternion_roundtrip(self):
        q = np.array([[.1,.3,-.4,.85],[-.91,.1,.2,.3],[.2,.92,.1,-.1],[.2,.1,-.97,.1]])
        q /= np.linalg.norm(q,axis=1)[:,None]
        np.testing.assert_allclose(abs(np.sum(q*unpack(pack(q)),axis=1)),1,atol=1e-9)

    def test_bad_file(self):
        with self.assertRaises(ValueError):
            Clip(__file__)

    def source(self):
        root = Path(__file__).resolve().parents[2]
        return Path(os.getenv('ABYSS_EEL_SOURCE',root/'outputs/V0.17/Y3-Abyss-V017/Native-9704/AbyssV017_9704/custom/Char/134218397'))

    def test_human_rigid_hip_and_shared_hammer(self):
        result = audit(self.source().parent/'134255026','human',1.28,['build'])
        self.assertAlmostEqual(result['metrics']['hip_cm'],5.145,delta=.01)
        self.assertEqual(result['metrics']['Hip_deg'],0)
        self.assertTrue({'missing build','missing hurt','missing die','Hip_deg < 8',
                         'ShinL_deg < 35','ElbowR_deg < 10'} <= set(result['errors']))

    def test_natural_and_overextended_swim(self):
        from test_support.eel_motion import swim
        source = self.source()
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)/'eel'
            shutil.copytree(source, folder)
            natural = rebuild(folder)
            for key, expected in [('Head_px', 29.8947), ('Fin_px', 29.4449)]:
                self.assertAlmostEqual(natural['metrics'][key], expected, places=3)
            form = {'form': {'anim_dir':folder, 'scale':.364}}
            for rig in ('snake','long_body'):
                self.assertIsNone(animation({'rig':rig,'required_clips':['skill']},form))
            data = swim(Clip(source/'walk.anim'), Clip(source/'attack1_x.anim'), .45)
            (folder/'walk.anim').write_bytes(data)
            bad = audit(folder, 'snake', .364, ['skill'])
            self.assertAlmostEqual(bad['metrics']['Fin_px'], 51.8861, places=3)
            for rig in ('snake','long_body'):
                error = animation({'rig':rig,'required_clips':['skill']},form)
                self.assertIn('Head_px > 32',error)
                self.assertIn('Fin_px > 32',error)

    def test_native_eel(self):
        source = self.source()
        if not source.is_dir():
            self.fail('Restore Native-9704 or set ABYSS_EEL_SOURCE to the baseline Char/134218397')
        old = audit(source,'snake',.364,['skill'])
        self.assertTrue({'missing skill','Head_px < 7','Fin_px < 12','attack_spine_fraction < 0.5'} <= set(old['errors']))
        self.assertAlmostEqual(old['metrics']['world_step_px'],.28,delta=.01)
        self.assertEqual(old['metrics']['attack_spine_fraction'],0)
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)/'eel'
            shutil.copytree(source,folder)
            result = rebuild(folder)
            self.assertEqual(result['errors'],[])
            form = {'form':{'anim_dir':folder,'scale':.364}}
            criteria = {'rig':'snake','required_clips':['skill']}
            self.assertIsNone(animation(criteria,form))
            self.assertIn('skill',animation(dict(criteria,required_clips=['walk']),form))
            self.assertIn('skill',animation(criteria,dict(form,behavior={'skill_clips':['charged']})))
            attack = Clip(folder/'attack1_x.anim')
            self.assertAlmostEqual(attack.times[attack.points()['Head'][:,0].argmax()],625,delta=17)
            for name in ['walk','skill']:
                for p in Clip(folder/(name+'.anim')).points().values():
                    np.testing.assert_allclose(p[0],p[-1],atol=.001)
            # Moving a single root must not satisfy projected motion or phase.
            original = (folder/'walk.anim').read_bytes()
            frozen = Clip(folder/'walk.anim')
            for k,b in frozen.bones.items():
                b.pos[:] = b.pos[0]
                b.packed[:] = b.packed[0]
            frozen.bones['Root'].pos[:,2] += np.linspace(0,.05,len(frozen.times))
            (folder/'walk.anim').write_bytes(frozen.data)
            rejected = animation(criteria,form)
            self.assertIn('Head_px', rejected)
            self.assertIn('Fin_px', rejected)
            self.assertIn('phase_progress', rejected)
            (folder/'walk.anim').write_bytes(original)
            shutil.copyfile(folder/'walk.anim',folder/'skill.anim')
            self.assertIn('duplicate',animation(criteria,form))
            shutil.copyfile(source/'attack1_x.anim',folder/'attack1_x.anim')
            self.assertIn('attack_spine_fraction',animation(criteria,form))
