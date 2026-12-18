import copy
import hashlib
import json
import unittest
from unittest.mock import patch
from ingest import BASE, build, parse, source_text, validate_draw
from preview import make_preview

class DisplayGuardTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.draw = json.loads((BASE / "draw.json").read_text())
        cls.data = json.loads((BASE / "fixtures.json").read_text())
        cls.template = (BASE / "preview.template.html").read_text()

    def test_draw_disagreement(self):
        bad = copy.deepcopy(self.draw["groups"])
        bad["L"][0] = "Sweden"
        with self.assertRaisesRegex(ValueError, "official draw membership"):
            validate_draw(self.data["groups"], bad)

    def test_changed_pdf_pin(self):
        with patch("ingest.hashlib.sha256", return_value=hashlib.sha256(b"unexpected bytes")):
            with self.assertRaisesRegex(ValueError, "hash changed"):
                source_text("group")

    def test_preview_rejects_forecast_and_utc(self):
        for where,key,val in [("root","forecasts_enabled",True),("row","kickoff_utc","2027-03-26T19:45:00Z")]:
            bad = copy.deepcopy(self.data)
            (bad if where=="root" else bad["fixtures"][0])[key]=val
            with self.assertRaisesRegex(ValueError,"display-only"):
                make_preview(bad,self.template)

    def test_deterministic_preview_and_data(self):
        fixtures,groups=parse(source_text("group"),"group")
        self.assertEqual(self.data,build(fixtures,groups))
        self.assertEqual(make_preview(self.data,self.template),(BASE/"preview.html").read_text())

    def test_preview_fails_if_fixture_disappears(self):
        bad=copy.deepcopy(self.data)
        bad["fixtures"].pop()
        with self.assertRaises(ValueError):
            make_preview(bad,self.template)

if __name__=="__main__":
    unittest.main()
