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


class DoubleTrackTest(unittest.TestCase):
    """Separación de una doble vía con un escape (cambio de vía) en dos ejes."""

    @staticmethod
    def _seg(seg_id, coords, a, b):
        return {"id": seg_id, "geometry": LineString(coords).wkb,
                "connectors": [{"connector_id": a, "at": 0.0}, {"connector_id": b, "at": 1.0}],
                "rail_flags": None, "level_rules": None}

    def test_side_of(self):
        from shapely.geometry import Point
        north = (0.0, 1.0)
        self.assertEqual(bd.side_of(Point(-2, 0), Point(2, 0), north), "izquierda")
        self.assertEqual(bd.side_of(Point(2, 0), Point(-2, 0), north), "derecha")

    def test_two_disjoint_paths_avoid_the_crossover(self):
        # Dos vías paralelas (oeste W*, este E*) unidas por un escape W1-E2.
        lon_w, lon_e = -103.35000, -103.34996   # ≈ 4 m de separación
        lat = [20.700, 20.701, 20.702, 20.703]
        g = bd.TrackGraph()
        for i in range(3):
            g.add_segment(self._seg(f"w{i}", [(lon_w, lat[i]), (lon_w, lat[i + 1])], f"W{i}", f"W{i + 1}"))
            g.add_segment(self._seg(f"e{i}", [(lon_e, lat[i]), (lon_e, lat[i + 1])], f"E{i}", f"E{i + 1}"))
        g.add_segment(self._seg("x", [(lon_w, lat[1]), (lon_e, lat[2])], "W1", "E2"))
        paths = bd.two_disjoint_paths(g, ["W0", "E0"], ["W3", "E3"])
        self.assertEqual(len(paths), 2)
        for path, lon in zip(paths, (lon_w, lon_e)):
            coords = [c for _, ls in path for c in ls.coords]
            self.assertTrue(all(abs(c[0] - lon) < 1e-9 for c in coords), "cada camino sigue su vía")
            self.assertAlmostEqual(coords[0][1], lat[0])
            self.assertAlmostEqual(coords[-1][1], lat[-1])
