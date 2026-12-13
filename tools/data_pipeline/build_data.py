#!/usr/bin/env python3
"""Pipeline offline de datos geográficos para Movilidad GDL (versión 0.1).

Descarga datos derivados de OpenStreetMap publicados por Overture Maps
Foundation (bucket público de S3, sin credenciales) y genera los archivos
versionados que consume el juego:

    data/map/municipalities.geojson   Límites municipales (5 municipios de la ZMG)
    data/map/roads.geojson            Vialidad principal (motorway..tertiary)
    data/map/railways.geojson         Otras vías férreas (contexto cartográfico)
    data/transport/tren_ligero/linea_1.json   Línea 1: estaciones y trazado

El juego NO ejecuta este script: solo lee los archivos generados.

Uso:
    pip install pyarrow shapely
    python3 tools/data_pipeline/build_data.py            # usa caché si existe
    python3 tools/data_pipeline/build_data.py --refresh  # vuelve a descargar

Datos © OpenStreetMap contributors (ODbL 1.0), distribuidos por Overture Maps.
"""
from __future__ import annotations

import argparse
import heapq
import json
import math
import re
import sys
import unicodedata
from pathlib import Path

import pyarrow.compute as pc
import pyarrow.dataset as ds
import pyarrow.fs as pafs
import pyarrow.parquet as pq
import shapely
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, mapping, shape
from shapely.ops import substring

ROOT = Path(__file__).resolve().parents[2]
CACHE_DIR = ROOT / "tools" / "data_pipeline" / ".cache"
CONFIG_PATH = Path(__file__).with_name("linea_1_config.json")

OVERTURE_RELEASE = "2026-11-18.0"
OVERTURE_BUCKET = f"overturemaps-us-west-2/release/{OVERTURE_RELEASE}"
SOURCE_INFO = {
    "provider": "Overture Maps Foundation",
    "release": OVERTURE_RELEASE,
    "upstream": "OpenStreetMap",
    "license": "ODbL-1.0",
    "attribution": "© OpenStreetMap contributors · Overture Maps Foundation",
}

# Área de interés para la red de transporte y la vialidad (lon/lat).
TRANSIT_BBOX = (-103.56, 20.44, -103.14, 20.84)
# Vialidad: envolvente de los cinco municipios (Zapopan llega a 21.0°N, Tlajomulco a 20.36°N).
ROADS_BBOX = (-103.67, 20.35, -103.13, 21.00)
# Área amplia para encontrar los polígonos municipales completos.
DIVISIONS_BBOX = (-104.5, 19.5, -102.0, 22.8)

ROAD_CLASSES = ["motorway", "trunk", "primary", "secondary", "tertiary"]
# Tolerancias de simplificación (grados). 0.00005° ≈ 5 m en Guadalajara.
ROAD_SIMPLIFY_DEG = 0.00005
MUNICIPALITY_SIMPLIFY_DEG = 0.0003
COORD_DECIMALS = 6          # ≈ 0.1 m: estaciones y trazado
ROAD_COORD_DECIMALS = 5     # ≈ 1 m: suficiente para la vialidad

# Distancia máxima entre una estación (promedio de sus stop_position, que
# están sobre la vía) y una vía para anclarla a ella (metros).
MAX_STATION_TO_TRACK_M = 20.0
EARTH_RADIUS_M = 6_371_008.8


# --------------------------------------------------------------------------
# Utilidades
# --------------------------------------------------------------------------

def normalize_name(text: str) -> str:
    """Normaliza nombres para comparar (sin acentos, minúsculas, sin signos)."""
    ascii_text = unicodedata.normalize("NFKD", text.lower()).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9 ]", "", ascii_text).strip()


def haversine_m(lon1: float, lat1: float, lon2: float, lat2: float) -> float:
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * EARTH_RADIUS_M * math.asin(math.sqrt(a))


class LocalMeters:
    """Proyección equirectangular local (metros) para cálculos de longitud."""

    def __init__(self, lat0: float):
        self.kx = math.radians(1) * EARTH_RADIUS_M * math.cos(math.radians(lat0))
        self.ky = math.radians(1) * EARTH_RADIUS_M

    def fwd(self, geom):
        return shapely.transform(geom, lambda c: c * [self.kx, self.ky])

    def inv(self, geom):
        return shapely.transform(geom, lambda c: c / [self.kx, self.ky])


LOCAL = LocalMeters(20.67)


def round_coords(coords, decimals: int = COORD_DECIMALS) -> list:
    return [[round(x, decimals), round(y, decimals)] for x, y in coords]


def write_json(path: Path, payload) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as fh:
        json.dump(payload, fh, ensure_ascii=False, separators=(",", ":"))
        fh.write("\n")
    print(f"  escrito {path.relative_to(ROOT)} ({path.stat().st_size / 1024:.0f} KiB)")


def write_pretty_json(path: Path, payload) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as fh:
        json.dump(payload, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    print(f"  escrito {path.relative_to(ROOT)} ({path.stat().st_size / 1024:.0f} KiB)")


# --------------------------------------------------------------------------
# Descarga (con caché local)
# --------------------------------------------------------------------------

def overture_fetch(name: str, theme: str, typ: str, bbox, extra_filter=None, columns=None, refresh=False):
    cache_file = CACHE_DIR / f"{name}.parquet"
    if cache_file.exists() and not refresh:
        return pq.read_table(cache_file)
    print(f"  descargando {theme}/{typ} ({name}) de Overture {OVERTURE_RELEASE}...")
    s3 = pafs.S3FileSystem(anonymous=True, region="us-west-2")
    dataset = ds.dataset(f"{OVERTURE_BUCKET}/theme={theme}/type={typ}/", filesystem=s3, format="parquet")
    flt = (
        (pc.field("bbox", "xmin") >= bbox[0]) & (pc.field("bbox", "xmax") <= bbox[2])
        & (pc.field("bbox", "ymin") >= bbox[1]) & (pc.field("bbox", "ymax") <= bbox[3])
    )
    if extra_filter is not None:
        flt = flt & extra_filter
    table = dataset.to_table(filter=flt, columns=columns)
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    pq.write_table(table, cache_file)
    return table


def osm_id(record: dict) -> str:
    """Devuelve el identificador OSM (p. ej. 'n9499989123') sin la versión."""
    return record["sources"][0]["record_id"].split("@")[0]


# --------------------------------------------------------------------------
# Municipios
# --------------------------------------------------------------------------

def build_municipalities(config: dict, refresh: bool) -> dict:
    table = overture_fetch("divisions", "divisions", "division_area", DIVISIONS_BBOX,
                           pc.field("subtype") == "county", refresh=refresh).to_pylist()
    by_osm = {osm_id(r): r for r in table if r["country"] == "MX"}
    features = []
    for muni in config["municipalities"]:
        rec = by_osm.get(muni["osm_relation"])
        if rec is None:
            raise SystemExit(f"ERROR: municipio {muni['name']} ({muni['osm_relation']}) no encontrado")
        geom = shapely.from_wkb(rec["geometry"])
        geom = geom.simplify(MUNICIPALITY_SIMPLIFY_DEG, preserve_topology=True)
        polys = list(geom.geoms) if isinstance(geom, MultiPolygon) else [geom]
        # Se conservan sólo los anillos exteriores relevantes (> 0.1 km²).
        polys = [p for p in polys if p.area > 1e-5]
        label = rec["geometry"] and shapely.from_wkb(rec["geometry"]).representative_point()
        features.append({
            "type": "Feature",
            "properties": {
                "id": muni["id"],
                "name": muni["name"],
                "osm_id": muni["osm_relation"],
                "label_lon": round(label.x, COORD_DECIMALS),
                "label_lat": round(label.y, COORD_DECIMALS),
            },
            "geometry": {
                "type": "MultiPolygon",
                "coordinates": [[round_coords(p.exterior.coords)] for p in polys],
            },
        })
    return {"type": "FeatureCollection", "source": SOURCE_INFO, "features": features}


# --------------------------------------------------------------------------
# Vialidad y vías férreas de contexto
# --------------------------------------------------------------------------

def build_roads(refresh: bool) -> dict:
    table = overture_fetch(
        "roads", "transportation", "segment", ROADS_BBOX,
        (pc.field("subtype") == "road") & pc.field("class").isin(ROAD_CLASSES),
        columns=["id", "geometry", "class", "names"], refresh=refresh,
    ).to_pylist()
    features = []
    for rec in table:
        line = shapely.from_wkb(rec["geometry"]).simplify(ROAD_SIMPLIFY_DEG)
        if line.is_empty or line.length == 0:
            continue
        props = {"class": rec["class"]}
        name = (rec["names"] or {}).get("primary")
        if name:
            props["name"] = name
        features.append({"type": "Feature", "properties": props,
                         "geometry": {"type": "LineString", "coordinates": round_coords(line.coords, ROAD_COORD_DECIMALS)}})
    return {"type": "FeatureCollection", "source": SOURCE_INFO, "features": features}


def fetch_rail(refresh: bool) -> list:
    return overture_fetch("rail", "transportation", "segment", TRANSIT_BBOX,
                          pc.field("subtype") == "rail", refresh=refresh).to_pylist()


def build_context_railways(rail: list, line1_osm_name: str) -> dict:
    """Vías férreas que NO son la Línea 1 (carga, otras líneas): sólo contexto visual."""
    features = []
    for rec in rail:
        name = (rec["names"] or {}).get("primary") or ""
        if name == line1_osm_name:
            continue
        line = shapely.from_wkb(rec["geometry"]).simplify(ROAD_SIMPLIFY_DEG)
        category = "urban_rail" if rec["class"] in ("light_rail", "subway", "tram", "monorail") else "mainline"
        features.append({"type": "Feature", "properties": {"category": category},
                         "geometry": {"type": "LineString", "coordinates": round_coords(line.coords)}})
    return {"type": "FeatureCollection", "source": SOURCE_INFO, "features": features}


# --------------------------------------------------------------------------
# Línea 1: trazado
# --------------------------------------------------------------------------

def _ranges(rules, predicate):
    """Convierte reglas lineales de Overture en intervalos [a, b] de fracción."""
    out = []
    for rule in rules or []:
        if predicate(rule):
            between = rule.get("between") or [0.0, 1.0]
            out.append((float(between[0]), float(between[1])))
    return out


def level_at(fraction: float, tunnel_ranges, below_ranges, above_ranges) -> str:
    """Clasifica un punto de un segmento: subterraneo / deprimido / elevado / superficie."""
    inside = lambda rs: any(a <= fraction <= b for a, b in rs)
    if inside(tunnel_ranges):
        return "subterraneo"
    if inside(below_ranges):
        return "deprimido"
    if inside(above_ranges):
        return "elevado"
    return "superficie"


class TrackGraph:
    """Grafo no dirigido de la vía: nodos = conectores Overture, aristas = tramos."""

    def __init__(self):
        self.node_xy: dict[str, tuple[float, float]] = {}
        # adyacencia: nodo -> lista de (vecino, longitud_m, pieces)
        # pieces: lista de (nivel, LineString en lon/lat) en sentido nodo -> vecino
        self.adj: dict[str, list] = {}

    def add_segment(self, rec: dict, anchors: dict[str, Point] | None = None) -> None:
        """Añade un segmento Overture al grafo.

        anchors: puntos (en lon/lat) que deben existir como nodos; si un punto
        está a menos de MAX_STATION_TO_TRACK_M del segmento, se crea un nodo
        virtual '<clave>@<id_segmento>' en su proyección sobre la vía.
        """
        geom_ll = shapely.from_wkb(rec["geometry"])
        geom_m = LOCAL.fwd(geom_ll)
        total = geom_m.length
        connectors = [{"connector_id": c["connector_id"], "at": float(c["at"])} for c in rec["connectors"]]
        for key, pt in (anchors or {}).items():
            pt_m = LOCAL.fwd(pt)
            if geom_m.distance(pt_m) <= MAX_STATION_TO_TRACK_M:
                connectors.append({"connector_id": f"{key}@{rec['id']}", "at": geom_m.project(pt_m) / total})
        flags = rec["rail_flags"] or []
        tunnel = _ranges(flags, lambda r: "is_tunnel" in (r.get("values") or []))
        bridge = _ranges(flags, lambda r: "is_bridge" in (r.get("values") or []))
        below = _ranges(rec["level_rules"], lambda r: (r.get("value") or 0) < 0)
        above = _ranges(rec["level_rules"], lambda r: (r.get("value") or 0) > 0) + bridge
        breakpoints = sorted({0.0, 1.0, *[v for rng in tunnel + below + above for v in rng]})

        connectors.sort(key=lambda c: c["at"])
        for a, b in zip(connectors, connectors[1:]):
            fa, fb = float(a["at"]), float(b["at"])
            if fb <= fa:
                continue
            cuts = [fa] + [x for x in breakpoints if fa < x < fb] + [fb]
            pieces = []
            for c0, c1 in zip(cuts, cuts[1:]):
                part_m = substring(geom_m, c0 * total, c1 * total)
                lvl = level_at((c0 + c1) / 2, tunnel, below, above)
                pieces.append((lvl, LOCAL.inv(part_m)))
            for conn, frac in ((a, fa), (b, fb)):
                pt = LOCAL.inv(geom_m.interpolate(frac * total))
                self.node_xy.setdefault(conn["connector_id"], (pt.x, pt.y))
            length = (fb - fa) * total
            reverse = [(lvl, LineString(list(ls.coords)[::-1])) for lvl, ls in reversed(pieces)]
            self.adj.setdefault(a["connector_id"], []).append((b["connector_id"], length, pieces))
            self.adj.setdefault(b["connector_id"], []).append((a["connector_id"], length, reverse))

    def nearest_node(self, lon: float, lat: float, prefix: str = "") -> tuple[str, float]:
        candidates = [kv for kv in self.node_xy.items() if kv[0].startswith(prefix)] or list(self.node_xy.items())
        best = min(candidates, key=lambda kv: haversine_m(lon, lat, *kv[1]))
        return best[0], haversine_m(lon, lat, *best[1])

    def shortest_path(self, src: str, dst: str) -> list:
        """Dijkstra; devuelve las pieces (nivel, LineString) del camino o None."""
        dist = {src: 0.0}
        prev: dict[str, tuple[str, list]] = {}
        heap = [(0.0, src)]
        while heap:
            d, node = heapq.heappop(heap)
            if node == dst:
                break
            if d > dist.get(node, math.inf):
                continue
            for nxt, length, pieces in self.adj.get(node, []):
                nd = d + length
                if nd < dist.get(nxt, math.inf):
                    dist[nxt] = nd
                    prev[nxt] = (node, pieces)
                    heapq.heappush(heap, (nd, nxt))
        if dst not in dist:
            return None
        out = []
        node = dst
        while node != src:
            parent, pieces = prev[node]
            out = pieces + out
            node = parent
        return out


def merge_sections(pieces: list) -> list:
    """Une piezas consecutivas del mismo nivel en secciones continuas."""
    sections = []
    for lvl, line in pieces:
        coords = list(line.coords)
        if sections and sections[-1]["level"] == lvl:
            sections[-1]["coords"].extend(coords[1:])
        else:
            if sections:
                # Garantiza continuidad: la sección nueva arranca donde acaba la anterior.
                coords[0] = sections[-1]["coords"][-1]
            sections.append({"level": lvl, "coords": coords})
    return sections


# --------------------------------------------------------------------------
# Línea 1: estaciones
# --------------------------------------------------------------------------

LOCATION_TO_TYPE = {"underground": "subterranea", "overground": "superficial", "overhead": "elevada"}
LEVEL_TO_TYPE = {"subterraneo": "subterranea", "deprimido": "deprimida",
                 "superficie": "superficial", "elevado": "elevada"}


def find_station_features(transit: list, osm_name: str) -> tuple[dict, list]:
    """Encuentra el objeto estación y sus stop_position de Mi Tren para un nombre OSM."""
    target = normalize_name(osm_name)
    station, stops = None, []
    for rec in transit:
        tags = dict(rec["source_tags"] or [])
        if tags.get("network") != "Mi Tren" or tags.get("light_rail") != "yes":
            continue
        name = (rec["names"] or {}).get("primary") or ""
        if normalize_name(name) != target:
            continue
        if rec["class"] == "stop_position":
            stops.append(rec)
        elif tags.get("public_transport") == "station" or rec["class"] in ("railway_halt", "railway_station"):
            station = rec
    if station is None or not stops:
        raise SystemExit(f"ERROR: estación '{osm_name}' sin objeto estación o stop_position en OSM")
    return station, stops


def build_line_1(config: dict, transit: list, rail: list) -> dict:
    line_cfg = config["line"]
    found = []
    for st_cfg in config["stations"]:
        station_rec, stops = find_station_features(transit, st_cfg["osm_name"])
        pts = [shapely.from_wkb(s["geometry"]) for s in stops]
        found.append((st_cfg, station_rec, stops, Point(sum(p.x for p in pts) / len(pts), sum(p.y for p in pts) / len(pts))))

    graph = TrackGraph()
    anchors = {f"station:{cfg['id']}": pt for cfg, _, _, pt in found}
    for rec in rail:
        if ((rec["names"] or {}).get("primary") or "") == line_cfg["osm_route_name"]:
            graph.add_segment(rec, anchors)
    print(f"  grafo de vía L1: {len(graph.node_xy)} nodos")

    stations = []
    for order, (st_cfg, station_rec, stops, pt) in enumerate(found, start=1):
        tags = dict(station_rec["source_tags"] or [])
        prefix = f"station:{st_cfg['id']}@"
        nodes = [n for n in graph.node_xy if n.startswith(prefix)]
        if not nodes:
            raise SystemExit(f"ERROR: {st_cfg['name']} está a más de {MAX_STATION_TO_TRACK_M:.0f} m de la vía de L1")
        stations.append({
            "cfg": st_cfg, "order": order, "lon": pt.x, "lat": pt.y, "nodes": nodes,
            "osm_station": osm_id(station_rec), "osm_stops": sorted(osm_id(s) for s in stops),
            "osm_name": (station_rec["names"] or {}).get("primary"),
            "location_tag": tags.get("location"),
        })

    # Trazado: cada estación tiene un nodo por vía (doble vía). Se elige la
    # secuencia de nodos que minimiza la longitud total (programación dinámica),
    # lo que evita retrocesos por cambios de vía innecesarios.
    best = {n: (0.0, []) for n in stations[0]["nodes"]}
    for st in stations[1:]:
        nxt = {}
        for dst in st["nodes"]:
            options = []
            for src, (cost, pieces_so_far) in best.items():
                leg = graph.shortest_path(src, dst)
                if leg is None:
                    continue
                leg_len = sum(LOCAL.fwd(ls).length for _, ls in leg)
                options.append((cost + leg_len, pieces_so_far + leg))
            if options:
                nxt[dst] = min(options, key=lambda o: o[0])
        if not nxt:
            raise SystemExit(f"ERROR: no hay camino en la vía hasta {st['cfg']['name']}")
        best = nxt
    _, pieces = min(best.values(), key=lambda o: o[0])
    pieces = [(lvl, ls) for lvl, ls in pieces if ls.length > 0]
    sections = merge_sections(pieces)

    # Nivel de la vía en cada estación (para el tipo cuando OSM no lo indica).
    route_pieces_m = [(lvl, LOCAL.fwd(ls)) for lvl, ls in pieces]
    for st in stations:
        p = LOCAL.fwd(Point(st["lon"], st["lat"]))
        lvl, _ = min(route_pieces_m, key=lambda it: it[1].distance(p))
        st["track_level"] = lvl

    out_stations = []
    for i, st in enumerate(stations):
        if st["location_tag"] in LOCATION_TO_TYPE:
            st_type, type_source = LOCATION_TO_TYPE[st["location_tag"]], "osm_location_tag"
        else:
            st_type, type_source = LEVEL_TO_TYPE[st["track_level"]], "osm_track_level"
        out_stations.append({
            "id": st["cfg"]["id"],
            "name": st["cfg"]["name"],
            "order": st["order"],
            "lat": round(st["lat"], COORD_DECIMALS),
            "lon": round(st["lon"], COORD_DECIMALS),
            "type": st_type,
            "line_id": line_cfg["id"],
            "previous_station_id": stations[i - 1]["cfg"]["id"] if i > 0 else None,
            "next_station_id": stations[i + 1]["cfg"]["id"] if i < len(stations) - 1 else None,
            "source": {
                "osm_name": st["osm_name"],
                "osm_station": st["osm_station"],
                "osm_stop_positions": st["osm_stops"],
                "type_source": type_source,
                "track_level": st["track_level"],
            },
        })

    length_m = sum(LOCAL.fwd(ls).length for _, ls in pieces)
    return {
        "schema_version": 1,
        "line": {
            "id": line_cfg["id"],
            "name": line_cfg["name"],
            "system_id": line_cfg["system_id"],
            "system_name": line_cfg["system_name"],
            "operator": line_cfg["operator"],
            "mode": "tren_ligero",
            "color": line_cfg["color"],
            "route_length_m": round(length_m),
        },
        "stations": out_stations,
        "route": {
            "sections": [{"level": s["level"], "coordinates": round_coords(s["coords"])} for s in sections],
        },
        "source": {**SOURCE_INFO,
                   "notes": "Coordenadas = promedio de los nodos stop_position de OSM de cada estación. "
                            "Trazado = camino más corto sobre las vías OSM etiquetadas como Línea 1."},
    }


# --------------------------------------------------------------------------

def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--refresh", action="store_true", help="ignora la caché y vuelve a descargar")
    args = parser.parse_args(argv)
    config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))

    print("Municipios...")
    write_json(ROOT / "data/map/municipalities.geojson", build_municipalities(config, args.refresh))
    print("Vialidad...")
    write_json(ROOT / "data/map/roads.geojson", build_roads(args.refresh))
    print("Vías férreas...")
    rail = fetch_rail(args.refresh)
    write_json(ROOT / "data/map/railways.geojson", build_context_railways(rail, config["line"]["osm_route_name"]))
    print("Línea 1...")
    transit = overture_fetch("transit", "base", "infrastructure", TRANSIT_BBOX,
                             pc.field("subtype") == "transit", refresh=args.refresh).to_pylist()
    write_pretty_json(ROOT / "data/transport/tren_ligero/linea_1.json", build_line_1(config, transit, rail))
    print("Listo.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
