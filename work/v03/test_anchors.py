"""Replay the packaging checks without a game client. Run with python -B work/v03/test_anchors.py."""
import unittest

from anchors import verify_anchors


def hit(run, number, time, target=1, lethal=False, wall=False):
    body = '325,125'
    bow = '-' if wall else body
    sample = (f'[AbyssWall] FIXED round={run} hit={number} target={target} '
              f'phase=impact body={body} bow={bow}\n')
    return (f'[AbyssWall] HIT round={run} t={time} target={target} lethal={str(lethal).lower()}\n'
            + sample + ('' if lethal else sample.replace('impact', 'settled')))


SITE = '[AbyssWall] SITE round=1 target=1 kind=tower xy=325,125\n'
END = '[AbyssV03] HIT_TOTAL scene=default round=1 count=2\n'
LOG = SITE + hit(1, 1, 12) + hit(1, 2, 14, lethal=True) + END


class Anchors(unittest.TestCase):
    def test_killing_hit_has_no_delayed_sample(self):
        self.assertEqual(verify_anchors(LOG, 'D6'), 2)

    def test_incomplete_or_wrong_evidence(self):
        for broken in (
            '', END, LOG.replace(SITE, ''), LOG.replace(END, ''),
            LOG.replace('FIXED', 'REMOVED'), LOG.replace('FIXED', 'REMOVED', 1),
            LOG.replace('phase=settled', 'phase=impact'),
            LOG.replace('hit=2', 'hit=1'), LOG.replace('target=1 phase', 'target=2 phase'),
            LOG.replace('body=325,125', 'body=-532.93,238.97'),
            LOG.replace('bow=325,125', 'bow=326,125'), LOG.replace('bow=325,125', 'bow=-'),
            LOG.replace('325,125 bow=325,125', '400,125 bow=400,125'),
            LOG.replace('body=325,125', 'body=nan,125'), LOG.replace('count=2', 'count=1'),
            LOG.replace('t=14', 't=20').replace('phase=settled', 'bad=settled'),
        ):
            with self.subTest(log=broken), self.assertRaises(ValueError):
                verify_anchors(broken, 'D6')

    def test_two_attackers_and_early_destruction(self):
        first = hit(1, 1, 12).splitlines(keepends=True)
        second = hit(1, 2, 12.17)
        log = SITE + ''.join(first[:2]) + second + first[2] + END
        self.assertEqual(verify_anchors(log, 'D6'), 2)
        with self.assertRaises(ValueError):
            verify_anchors(log.replace(first[2], ''), 'D6')
        killed = SITE + ''.join(first[:2]) + hit(1, 2, 12.17, lethal=True) + END
        self.assertEqual(verify_anchors(killed, 'D6'), 2)
        with self.assertRaises(ValueError):
            verify_anchors(killed.replace('12.17', '13.5'), 'D6')

    def test_new_round_reuses_order_id_for_wall(self):
        stay = LOG.replace('default', 'stay')
        move = (SITE.replace('round=1', 'round=2').replace('tower', 'wall')
                + hit(2, 1, 60, wall=True)
                + '[AbyssV03] HIT_TOTAL scene=move round=2 count=1\n')
        self.assertEqual(verify_anchors(stay + move, 'compare'), 3)
        with self.assertRaises(ValueError):
            verify_anchors(stay + move.replace('body=325', 'body=310'), 'compare')
        with self.assertRaises(ValueError):
            verify_anchors(stay, 'compare')

    def test_same_frame_overkill_still_requires_impact(self):
        # Both attacks were measured before the first one destroyed the tower.
        extra = hit(1, 2, 12).splitlines(keepends=True)[:2]
        extra[0] = extra[0].replace('lethal=false', 'before=0 actual=0 after=0 lethal=false')
        log = SITE + hit(1, 1, 12, lethal=True) + ''.join(extra) + END
        self.assertEqual(verify_anchors(log, 'D6'), 2)
        for invalid in (log.replace(extra[1], ''), log.replace('actual=0', 'actual=1'),
                        log.replace(extra[0], extra[0].replace('t=12', 't=14'))):
            with self.assertRaises(ValueError):
                verify_anchors(invalid, 'D6')

    def test_last_delayed_sample_after_result(self):
        a, b, late = hit(1, 1, 12).splitlines(keepends=True)
        log = SITE + a + b + END.replace('count=2', 'count=1') + late
        self.assertEqual(verify_anchors(log, 'D6'), 1)


if __name__ == '__main__':
    unittest.main()
