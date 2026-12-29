import unittest
from gpx_audit import distance
from gpx_review_helpers import smooth_elevation, match_checkpoint

class ReviewTests(unittest.TestCase):
    def test_distance(self):
        self.assertAlmostEqual(distance((0,0),(0,1)),111195,delta=2)
    def test_spike(self):
        p=[(0,i/1000,z) for i,z in enumerate([10,10,1000,10,10])]
        self.assertEqual(smooth_elevation(p)[2][2],10)
    def test_missing(self):
        self.assertIsNone(smooth_elevation([(0,0,None)])[0][2])
    def test_checkpoint(self):
        r=match_checkpoint([[(0,0,0),(0,.001,0)]],(0,.001))
        self.assertTrue(r['within_tolerance'])
        self.assertAlmostEqual(r['chainage_km'],.111195,places=5)
    def test_outside(self):
        self.assertFalse(match_checkpoint([[(0,0,0)]],(0,1))['within_tolerance'])
    def test_invalid(self):
        with self.assertRaises(ValueError):
            match_checkpoint([[(0,0,0)]],(91,0))
    def test_empty(self):
        with self.assertRaises(ValueError):
            match_checkpoint([], (0,0))
if __name__=='__main__':
    unittest.main()
