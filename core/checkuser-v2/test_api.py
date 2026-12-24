import account as a
import unittest
import json

class AccountTest(unittest.TestCase):
    def test_modes(self):
        rows={}
        for m in a.MODES:
            token=a.issue(rows,m,'p','cliente','2000-01-01',2,'Plano')
            self.assertNotIn(token,json.dumps(rows))
            user=a.lookup(rows,'Bearer '+token,'p',m)
            self.assertTrue(user['expired'])
            self.assertNotIn('active_connections',user)
            self.assertNotIn('digest',user)
            self.assertIsNone(a.lookup(rows,'Bearer '+token,'outro',m))
            self.assertIsNone(a.lookup(rows,'Bearer '+token,'p','SSH_DIRECT'))
            new=a.issue(rows,m,'p','cliente',None,None,'')
            self.assertIsNone(a.lookup(rows,'Bearer '+token,'p',m))
            rows.pop(m+'/p/cliente')
            self.assertIsNone(a.lookup(rows,'Bearer '+new,'p',m))

if __name__=='__main__':
    unittest.main()
