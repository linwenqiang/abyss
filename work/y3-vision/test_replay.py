import csv,unittest
from replay import compile_steps,here

class ReplayTests(unittest.TestCase):
    def test_one_change(self):
        def route(name):
            return list(csv.reader((here/name).read_text().splitlines()))
        base=route('guard.csv')
        extra=route('guard-step.csv')
        self.assertEqual(extra.pop(10),['54','move','-550','-140'])
        self.assertEqual(extra,base)
        self.assertIn('shot(4)',compile_steps(base))

    def test_invalid(self):
        for row in ('0,shot','3,focus,unknown,1800','2,build,9,1,2','4,move,1,2','1,shot,extra','1,move,1,x'):
            with self.subTest(row=row),self.assertRaises((RuntimeError,ValueError)):
                compile_steps([row.split(','),['3','shot']])

    def test_other_target(self):
        self.assertIn("focus('bow',1800)",compile_steps([['1','focus','bow','1800'],['2','shot']]))
