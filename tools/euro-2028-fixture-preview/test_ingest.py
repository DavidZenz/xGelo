import copy
import unittest
from ingest import parse, source_text, validate, build

class IngestTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.a, cls.groups = parse(source_text("group"), "group")
        cls.b, _ = parse(source_text("matchday"), "matchday")

    def test_pinned_sources_agree(self):
        validate(self.a,self.b,self.groups)
        self.assertEqual(len(self.a),192)

    def test_missing_or_changed_matchday_fails(self):
        for bad in [self.b[:-1], [(*self.b[0][:3],"00:00",*self.b[0][4:]),*self.b[1:]]]:
            with self.assertRaises(ValueError):
                validate(self.a,bad,self.groups)

    def test_duplicate_matches_fail_even_if_both_sources_agree(self):
        bad=[self.a[0],*self.a[:-1]]
        with self.assertRaisesRegex(ValueError,"directed pairs"):
            validate(bad,bad,self.groups)

    def test_malformed_group_fails(self):
        bad=copy.deepcopy(self.groups)
        bad["L"].append("Finland")
        with self.assertRaisesRegex(ValueError,"bad membership"):
            validate(self.a,self.b,bad)

    def test_austria_and_time_guardrails(self):
        data=build(self.a,self.groups)
        self.assertFalse(data["forecasts_enabled"])
        self.assertTrue(all(f["kickoff_utc"] is None for f in data["fixtures"]))
        k,m=(next(f for f in data["fixtures"] if f["date"]==d and (f["home"],f["away"])==pair)
             for d,pair in [("2027-03-26",("Kosovo","Austria")),("2027-03-29",("Austria","Moldova"))])
        self.assertEqual((k["group"],k["source_kickoff"],m["source_kickoff"],m["kickoff_status"]),
            ("L","20:45","20:45","federation_update"))
        self.assertEqual(m["display_kickoff"], "18:00")
        self.assertEqual(sum(f["kickoff_status"]=="conditional" for f in data["fixtures"]),6)

    def test_conditional_rules(self):
        rows = [f for f in build(self.a,self.groups)["fixtures"] if f["kickoff_status"] == "conditional"]
        for f in rows:
            role = {"D": "loses", "E": "wins"}[f["group"]]
            self.assertIn(f"20:45 if Norway {role}", f["note"])
            self.assertIn(f"18:00 if England {role}", f["note"])
        linked = [f for f in rows if "simultaneously" in f["note"]]
        self.assertEqual({(f["home"], f["away"]) for f in linked},
                         {("Romania", "Belarus"), ("QF2-WIN NOR/ENG", "Sweden")})
        self.assertEqual({f["date"] for f in linked}, {"2027-11-14"})
        for kind in ("group", "matchday"):
            for phrase in ("listed first", "simultaneously"):
                with self.assertRaisesRegex(ValueError, "kickoff rule"):
                    parse(source_text(kind).replace(phrase,""),kind)

if __name__ == "__main__":
    unittest.main()
