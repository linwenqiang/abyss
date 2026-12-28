"""Read-only regression and falsification tests. All image alterations are in memory."""
import copy
import contextlib
import io
import json
import os
from pathlib import Path
import re
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import numpy as np

import run
import offline
from compare import hybrid_score, score
from evidence import Images, Incomplete, chronology, fields, gestures, isolation, stamp
from judge import combat, controls, hud

ARCHIVE = Path(os.environ.get('Y3_VERIFY_ARCHIVE', run.RUNS))


def marker():
    seed=[0xab,0xcd,0x12,0x34,5,26]
    checksum=0
    for number in seed:
        checksum=(checksum*31+number)%251
    raw=np.asarray(seed+[checksum],dtype=np.uint8)
    bits=np.unpackbits(raw,bitorder='little')
    a=np.zeros((15,450,3),np.uint8)
    for i,bit in enumerate(bits):
        a[:,8*i:8*i+8]=[255,16,192] if bit else [0,245,205]
    return a


class SafetyAndScoring(unittest.TestCase):
    def test_quota_floor(self):
        with patch.object(run,'check_quota',return_value=10),patch.object(run.subprocess,'run') as invoke:
            with self.assertRaisesRegex(ValueError,'quota'):
                run.preflight()
            invoke.assert_not_called()

    def test_busy_means_no_launch(self):
        with patch.object(run,'check_quota',return_value=None), \
             patch.object(run.subprocess,'run') as invoke, \
             patch.object(run.subprocess,'CREATE_NO_WINDOW',0,create=True):
            invoke.return_value.stdout=b'"Game_x64h.exe","3456"'
            with self.assertRaisesRegex(ValueError,'busy'):
                run.preflight()
            self.assertEqual(len(invoke.mock_calls),1)
            self.assertEqual(invoke.call_args.args[0][0],'tasklist.exe')

    def test_stamp(self):
        self.assertEqual(stamp(marker(),'p0_abcd123400000000',True),(5,26))
        with self.assertRaisesRegex(Incomplete,'another run'):
            stamp(marker(),'p0_abcd123500000000',True)

    def test_bad_check_byte(self):
        data=marker()
        data[:,8*32:8*33]=[0,245,205]
        with self.assertRaisesRegex(Incomplete,'checksum'):
            stamp(data,'p0_abcd123400000000',True)

    def test_missing_colors(self):
        with self.assertRaisesRegex(Incomplete,'colors'):
            stamp(marker()*0,'p0_abcd123400000000',True)

    def test_abstention_never_counts_as_success(self):
        r=score([(True,'unknown'),(False,'unknown'),(True,'clear'),(False,'defect')])
        self.assertEqual(r,dict(tp=0,tn=0,fn=1,fp=1,unknown_positive=1,unknown_negative=1))

    def test_unknown_script_layout_rejected(self):
        run.local_env()
        with tempfile.TemporaryDirectory(dir=run.RUNS) as tmp:
            fixture=Path(tmp)/'fixture.lua'
            fixture.write_text('a a','utf8')
            for anchor in ('x','a'):
                with self.assertRaisesRegex(ValueError,'ambiguous anchor'):
                    run.replace(fixture.parent,fixture.name,anchor,'b')
            self.assertEqual(fixture.read_text('utf8'),'a a')

    def test_missing_optional_archive_does_not_leave_old_result(self):
        run.local_env()
        with tempfile.TemporaryDirectory(dir=run.RUNS) as tmp:
            scratch=Path(tmp)
            run.save(scratch/'offline.json',{'legacy348':{'returncode':0}})
            with patch.object(offline,'RUNS',scratch), \
                 patch.object(offline,'locate',return_value=scratch), \
                 patch.object(offline,'legacy',side_effect=FileNotFoundError('fixture')), \
                 patch.object(offline.shutil,'copytree'), \
                 patch.object(offline.subprocess,'run',return_value=SimpleNamespace(returncode=0,stdout=b'OK')), \
                 contextlib.redirect_stdout(io.StringIO()),contextlib.redirect_stderr(io.StringIO()):
                rc=offline.execute(SimpleNamespace(outputs=None,legacy=True))
            r=read(scratch/'offline.json')
            self.assertNotEqual(rc,0)
            self.assertEqual(r['legacy348']['returncode'],2)
            self.assertEqual([r[k]['returncode'] for k in ('replay','combat_tests','panel_test','slices_test')],[0]*4)


def read(path):
    return json.loads(path.read_bytes())


def failures():
    bad=[]
    def record(name,ok,*args):
        if not ok:
            bad.append(name)
    return bad,record


class RealReceiptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        reference=read(run.HERE/'cases.json')['samples']['B'][0]
        cls.folder=Path(os.environ.get('Y3_VERIFY_SAMPLE',ARCHIVE/reference))
        if not (cls.folder/'checksums.json').exists():
            if 'Y3_VERIFY_SAMPLE' in os.environ or 'Y3_VERIFY_ARCHIVE' in os.environ:
                raise ValueError('supplied sample unavailable')
            raise unittest.SkipTest('supply a clean paired or fast sample in Y3_VERIFY_SAMPLE')
        cls.meta=read(cls.folder/'manifest.json')
        cls.log=(cls.folder/'engine.log').read_text('utf8')
        cls.guard=isolation(cls.folder,cls.meta,cls.log)
        cls.states={s['name']:s for s in fields(cls.log,'RD_STATE')}
        cls.images=Images(cls.folder,cls.meta,cls.log)
        if cls.meta['fault']!='none' or cls.meta['capture']=='legacy':
            raise ValueError('need an unmutated paired or fast sample')

    def test_wire(self):
        r=gestures(self.folder,self.guard['pid'],self.log,self.states)
        self.assertEqual((r['steps'],r['presses'],r['keys']),(36,13,15))

    def test_wrong_owner(self):
        with self.assertRaisesRegex(Incomplete,'sender'):
            gestures(self.folder,self.guard['pid']+1,self.log,self.states)

    def test_missing_up(self):
        log=re.sub('RD_BUTTON [^\r\n]+ action=up ', 'no_receipt ',self.log,count=1)
        with self.assertRaisesRegex(Incomplete,'unexpected'):
            chronology(log)

    def test_late_first_attempt_cannot_use_retry(self):
        log=self.log.replace('name=edge3','name=reset',1)
        with self.assertRaises(Incomplete):
            chronology(log)
        s=copy.deepcopy(self.states)
        s['edge3'].update(wood='6',a='__####',asset='-',socket='-',selected='hero',woodOps='4')
        bad,record=failures()
        controls(s,self.log,record)
        self.assertEqual(s['center3']['wood'],'0')
        self.assertEqual(bad,['hitbox'])

    def test_wrong_or_unlocked_target_before_edge(self):
        for key,value in [('asset','2'),('a','___###'),('woodOps','5')]:
            with self.subTest(field=key):
                s=copy.deepcopy(self.states)
                s['hover3'][key]=value
                with self.assertRaisesRegex(Incomplete,'locked slot'):
                    controls(s,self.log,failures()[1])

    def test_single_f1_should_not_recenter(self):
        s=copy.deepcopy(self.states)
        s['center1'].update(camX=s['center1']['hx'],camY=s['center1']['hy'])
        bad,record=failures()
        controls(s,self.log,record)
        self.assertEqual(bad,['camera.doubleF1'])

    def test_no_glyphs_despite_legal_metadata(self):
        imgs=copy.copy(self.images)
        imgs.tiles={**imgs.tiles,4:np.zeros_like(imgs.tiles[4])}
        with self.assertRaisesRegex(Incomplete,'glyph'):
            hud(imgs,self.states,self.log,failures()[1])

    def test_hover_requires_pixels(self):
        imgs=copy.copy(self.images)
        imgs.tiles={**imgs.tiles,2:np.zeros_like(imgs.tiles[2])}
        bad,record=failures()
        hud(imgs,self.states,self.log,record)
        self.assertEqual(bad,['tooltip.pixels.2'])

    def test_old_hp_after_real_hit(self):
        log=self.log.replace('value=133/144','value=144/144')
        bad,record=failures()
        hud(self.images,self.states,log,record)
        self.assertEqual(bad,['health.afterImpact'])

    def test_mismatched_filled_width(self):
        log=re.sub(r'(RD_BOX shot=6 kind=sprite i=4 .+? w=)\S+',r'\g<1>125.48',self.log)
        bad,record=failures()
        hud(self.images,self.states,log,record)
        self.assertEqual(bad,['health.fill'])

    def test_numbers_cannot_share_a_track(self):
        box=re.findall(r'RD_BOX shot=4 kind=text i=1 [^\r\n]+',self.log)[0]
        log=re.sub(r'RD_BOX shot=4 kind=text i=2 [^\r\n]+',box.replace(' i=1 ',' i=2 '),self.log)
        bad,record=failures()
        hud(self.images,self.states,log,record)
        self.assertIn('health.labelPlacement',bad)

    def test_swap_damaged_site(self):
        log=self.log
        for kind,first,second,key in [('text',1,2,'value'),('sprite',4,6,'w')]:
            def pattern(i):
                return fr'(RD_BOX shot=6 kind={kind} i={i} .+? {key}=)(\S+)'
            a,b=(re.search(pattern(i),log)[2] for i in (first,second))
            log=re.sub(pattern(first),lambda m:m[1]+b,log)
            log=re.sub(pattern(second),lambda m:m[1]+a,log)
        bad,record=failures()
        hud(self.images,self.states,log,record)
        self.assertEqual(bad,['health.afterImpact','health.fill'])

    def test_gapped_telemetry(self):
        log=self.log.replace('RD_TICK i=40 ','OMITTED i=40 ',1)
        with self.assertRaisesRegex(Incomplete,'sparse'):
            combat(self.images,self.states,log,failures()[1])

    def test_swapped_enemy(self):
        log=re.sub(r'(RD_TICK i=45 .+? actor=)\d+',r'\g<1>999',self.log,count=1)
        with self.assertRaisesRegex(Incomplete,'identities'):
            combat(self.images,self.states,log,failures()[1])

    def test_missing_window(self):
        images=copy.copy(self.images)
        images.burst=[]
        with self.assertRaisesRegex(Incomplete,'window frames'):
            combat(images,self.states,self.log,failures()[1])

    def test_frozen_attack_despite_valid_engine_events(self):
        t=fields(self.log,'RD_TICK')
        images=copy.copy(self.images)
        fixed=next(rgb for i,_,rgb in images.burst if t[i-1]['target']!='-')
        images.burst=[(i,key,fixed if t[i-1]['target']!='-' else rgb) for i,key,rgb in images.burst]
        bad,record=failures()
        combat(images,self.states,self.log,record)
        self.assertIn('motion.attackChanged',bad)

    def test_post_hit_motion_does_not_excuse_a_frozen_windup(self):
        ticks=fields(self.log,'RD_TICK')
        def before_hit(i):
            return ticks[i-1]['target']!='-' and ticks[i-1]['hits']=='0'
        images=copy.copy(self.images)
        fixed=next(rgb for i,_,rgb in images.burst if before_hit(i))
        images.burst=[(i,key,fixed if before_hit(i) else rgb) for i,key,rgb in images.burst]
        bad,record=failures()
        combat(images,self.states,self.log,record)
        self.assertIn('motion.attackChanged',bad)

    def test_empty_review_trace_cannot_be_scored(self):
        if not (ARCHIVE/'hybrid.json').exists() and 'Y3_VERIFY_ARCHIVE' not in os.environ:
            self.skipTest('requires archived blinded review inputs')
        original=Path.read_text
        def missing(path,*args,**kwargs):
            return '' if path.name=='trace.txt' else original(path,*args,**kwargs)
        samples=read(run.HERE/'cases.json')['samples']
        primary={samples[k][0]:samples[k][2] for k in 'ABCD'}
        with patch.object(Path,'read_text',missing):
            with self.assertRaisesRegex(Incomplete,'hybrid'):
                hybrid_score(ARCHIVE,primary)

    def test_no_fake_isolation(self):
        bad={**self.meta,'source':'0'*64}
        with self.assertRaisesRegex(Incomplete,'identity'):
            isolation(self.folder,bad,self.log)

    def test_tampering_invalidates_evidence(self):
        with patch('evidence.artifacts',return_value={}):
            with self.assertRaisesRegex(Incomplete,'checksum'):
                isolation(self.folder,self.meta,self.log)


if __name__=='__main__':
    unittest.main()
