"""Pruebas unitarias de las funciones puras del pipeline de datos.

Ejecutar: python3 -m unittest discover -s tools/data_pipeline -p "test_*.py"
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from shapely.geometry import LineString  # noqa: E402

import build_data as bd  # noqa: E402


class NormalizeNameTest(unittest.TestCase):
    def test_accents_and_case(self):
        self.assertEqual(bd.normalize_name("División del Norte"), bd.normalize_name("Division del norte"))
        self.assertEqual(bd.normalize_name("Ávila Camacho"), "avila camacho")


class LevelAtTest(unittest.TestCase):
    def test_priority_tunnel_over_below(self):
        self.assertEqual(bd.level_at(0.5, [(0.4, 0.6)], [(0.0, 1.0)], []), "subterraneo")
        self.assertEqual(bd.level_at(0.9, [(0.4, 0.6)], [(0.0, 1.0)], []), "deprimido")
        self.assertEqual(bd.level_at(0.5, [], [], [(0.0, 1.0)]), "elevado")
        self.assertEqual(bd.level_at(0.5, [], [], []), "superficie")


class MergeSectionsTest(unittest.TestCase):
    def test_merges_same_level_and_keeps_continuity(self):
        pieces = [
            ("superficie", LineString([(0, 0), (1, 0)])),
            ("superficie", LineString([(1, 0), (2, 0)])),
            ("subterraneo", LineString([(2, 0), (3, 0)])),
        ]
        sections = bd.merge_sections(pieces)
        self.assertEqual([s["level"] for s in sections], ["superficie", "subterraneo"])
        self.assertEqual(sections[0]["coords"], [(0, 0), (1, 0), (2, 0)])
        self.assertEqual(sections[1]["coords"][0], sections[0]["coords"][-1])


class TrackGraphTest(unittest.TestCase):
    def test_shortest_path_over_connectors(self):
        g = bd.TrackGraph()
        rec = {
            "id": "seg",
            "geometry": LineString([(-103.35, 20.70), (-103.35, 20.71)]).wkb,
            "connectors": [{"connector_id": "a", "at": 0.0}, {"connector_id": "b", "at": 1.0}],
            "rail_flags": [{"values": ["is_tunnel"], "between": [0.5, 1.0]}],
            "level_rules": None,
        }
        g.add_segment(rec)
        pieces = g.shortest_path("a", "b")
        self.assertEqual([lvl for lvl, _ in pieces], ["superficie", "subterraneo"])
        self.assertIsNone(g.shortest_path("a", "zzz"))

    def test_station_anchor_creates_node(self):
        g = bd.TrackGraph()
        rec = {
            "id": "seg",
            "geometry": LineString([(-103.35, 20.70), (-103.35, 20.71)]).wkb,
            "connectors": [{"connector_id": "a", "at": 0.0}, {"connector_id": "b", "at": 1.0}],
            "rail_flags": None, "level_rules": None,
        }
        from shapely.geometry import Point
        g.add_segment(rec, {"station:X": Point(-103.35005, 20.705), "station:far": Point(-103.30, 20.705)})
        self.assertIn("station:X@seg", g.node_xy)
        self.assertNotIn("station:far@seg", g.node_xy)


if __name__ == "__main__":
    unittest.main()
