#!/usr/bin/env python3
"""
Generates Resources/Subnational/ireland-counties-places.geojson: the 32 traditional counties
of the island of Ireland (26 in the Republic + 6 in Northern Ireland), dissolved
from Natural Earth 10m admin-1 data, plus Great Britain as neutral backdrop.

Two different dissolves are needed because NE structures the two jurisdictions
differently:

• Republic of Ireland — NE ships 34 admin-1 features that are the modern local
  authorities, but they carry the *traditional* county ISO code in `iso_3166_2`.
  Grouping by that code collapses them back to the 26 traditional counties: the
  city/county pairs (Cork, Galway, Limerick, Waterford), Dublin's four
  authorities (all IE-D), and North/South Tipperary (both IE-TA) each dissolve
  into one county. This is exact — no boundary approximation.

• Northern Ireland — NE ships 26 legacy (1973) districts, and these DO NOT nest
  inside the 6 traditional counties: several straddle county lines (Belfast is in
  both Antrim and Down; Coleraine, Craigavon, Lisburn and Newry & Mourne likewise
  cross). There is therefore no exact way to build the 6 traditional counties
  from NE. Each whole district is instead assigned to its majority county
  (NI_COUNTIES below). The seams around those ~5 straddling districts are
  consequently approximate. This mirrors the deliberate whole-district-to-one-
  county assignment the English pack already makes for Stockton-on-Tees (Durham).

Because every county — ROI or NI — is unioned from whole NE polygons, adjacent
counties still share bit-for-bit border vertices (the topology rule in docs/decisions.md):
the only imprecision is county *attribution* of a few straddling NI districts,
never a gap or overlap. No simplification; the Swift LOD tiers handle overview
zoom.

Requires: Python 3.6+, Shapely, internet connection (~7 MB one-time download)
Usage:    uv run --project Scripts/python python Scripts/python/generate-ireland-counties.py
"""

import json, os, sys
from urllib.request import urlopen

from shapely.geometry import shape, mapping
from shapely.ops import unary_union

from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/ireland-counties-places.geojson")

# Pinned Natural Earth release. Do NOT use a moving ref (e.g. "master"): the
# generated GeoJSON is committed, and verify_data.py regenerates and byte-compares
# against it, so the source must be immutable for the check to be meaningful.
# Bump this tag deliberately, then regenerate and commit the resulting data.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_10m_admin_1_states_provinces.geojson"
)

# GBR regions in England / Wales / Scotland. Everything else under GBR is
# Northern Ireland (which NE ships as 26 legacy districts). Used to seed the
# Great Britain backdrop and, by exclusion, to identify NI districts.
NI_REGION = "Northern Ireland"

# Republic of Ireland: traditional county ISO 3166-2 code → in-app id + name.
# Grouping NE's 34 features by this code yields the 26 traditional counties.
ROI_COUNTIES = {
    "IE-CW": ("CAR", "Carlow"),
    "IE-CN": ("CAV", "Cavan"),
    "IE-CE": ("CLA", "Clare"),
    "IE-CO": ("COR", "Cork"),
    "IE-DL": ("DON", "Donegal"),
    "IE-D":  ("DUB", "Dublin"),
    "IE-G":  ("GAL", "Galway"),
    "IE-KY": ("KER", "Kerry"),
    "IE-KE": ("KID", "Kildare"),
    "IE-KK": ("KIL", "Kilkenny"),
    "IE-LS": ("LAO", "Laois"),
    "IE-LM": ("LEI", "Leitrim"),
    "IE-LK": ("LIM", "Limerick"),
    "IE-LD": ("LGF", "Longford"),
    "IE-LH": ("LOU", "Louth"),
    "IE-MO": ("MAY", "Mayo"),
    "IE-MH": ("MEA", "Meath"),
    "IE-MN": ("MON", "Monaghan"),
    "IE-OY": ("OFF", "Offaly"),
    "IE-RN": ("ROS", "Roscommon"),
    "IE-SO": ("SLI", "Sligo"),
    "IE-TA": ("TIP", "Tipperary"),
    "IE-WD": ("WAT", "Waterford"),
    "IE-WH": ("WME", "Westmeath"),
    "IE-WX": ("WEX", "Wexford"),
    "IE-WW": ("WIC", "Wicklow"),
}

# Northern Ireland: traditional county → member legacy districts (by GB ISO
# code), each district assigned wholly to its majority county. Straddling
# districts and their (approximate) assignment: Belfast→Antrim, Lisburn→Antrim,
# Coleraine→Londonderry, Craigavon→Armagh, Newry & Mourne→Down, Castlereagh→Down.
# ("Mid Ulster"/GB-CKT is NE's label for the Cookstown district → Tyrone.)
NI_COUNTIES = {
    "ANT": {"name": "Antrim", "districts": [
        "GB-ANT", "GB-BLA", "GB-BLY", "GB-BFS", "GB-CKF", "GB-LRN", "GB-LSB", "GB-MYL", "GB-NTA",
    ]},
    "ARM": {"name": "Armagh", "districts": ["GB-ARM", "GB-CGV"]},
    "DOW": {"name": "Down", "districts": [
        "GB-ARD", "GB-BNB", "GB-CSR", "GB-DOW", "GB-NYM", "GB-NDN",
    ]},
    "FER": {"name": "Fermanagh", "districts": ["GB-FER"]},
    "LDY": {"name": "Derry / Londonderry", "districts": [
        "GB-CLR", "GB-DRY", "GB-LMV", "GB-MFT",
    ]},
    "TYR": {"name": "Tyrone", "districts": ["GB-DGN", "GB-CKT", "GB-OMH", "GB-STB"]},
}

# Human-curated visual label centres (on-land, checked against each county's own
# geometry). Counties can be concave/multi-part (islands), so an algorithmic
# centroid may fall in the sea; these are used for the map label and route node.
LABEL_ANCHORS = {
    # Republic of Ireland
    "CAR": [-6.85, 52.72], "CAV": [-7.30, 54.00], "CLA": [-9.00, 52.87],
    "COR": [-8.80, 52.00], "DON": [-7.90, 54.95], "DUB": [-6.30, 53.35],
    "GAL": [-8.90, 53.40], "KER": [-9.55, 52.15], "KID": [-6.80, 53.15],
    "KIL": [-7.25, 52.55], "LAO": [-7.30, 52.99], "LEI": [-8.00, 54.10],
    "LIM": [-8.75, 52.50], "LGF": [-7.75, 53.72], "LOU": [-6.50, 53.92],
    "MAY": [-9.30, 53.85], "MEA": [-6.75, 53.60], "MON": [-6.95, 54.15],
    "OFF": [-7.60, 53.20], "ROS": [-8.25, 53.70], "SLI": [-8.55, 54.15],
    "TIP": [-7.95, 52.65], "WAT": [-7.65, 52.20], "WME": [-7.45, 53.55],
    "WEX": [-6.55, 52.40], "WIC": [-6.35, 52.95],
    # Northern Ireland
    "ANT": [-6.20, 54.85], "ARM": [-6.55, 54.30], "DOW": [-5.90, 54.35],
    "FER": [-7.60, 54.35], "LDY": [-6.95, 54.95], "TYR": [-7.10, 54.60],
}

# Minimum bbox span (degrees, both axes) for a MultiPolygon part to be kept.
# Removes tiny offshore islets that are invisible at quiz-game zoom levels.
MIN_PART_BBOX = 0.015


# -- Geometry helpers ---------------------------------------------------------

def _ring_2d(ring):
    """Strip elevation; round to 6 decimal places (~0.1 m precision)."""
    return [[round(c[0], 6), round(c[1], 6)] for c in ring]


def _is_meaningful(poly_coords):
    ext = poly_coords[0]
    lons = [c[0] for c in ext]
    lats = [c[1] for c in ext]
    return (max(lons) - min(lons)) >= MIN_PART_BBOX and (max(lats) - min(lats)) >= MIN_PART_BBOX


def clean_geom(geom):
    """
    Convert to 2-D and remove tiny polygon fragments from MultiPolygons.
    No simplification — county borders keep the original Natural Earth vertices
    so adjacent counties fit together without gaps or overlaps.
    """
    t = geom["type"]
    if t == "Polygon":
        return {"type": "Polygon", "coordinates": [_ring_2d(r) for r in geom["coordinates"]]}
    if t == "MultiPolygon":
        kept = [
            [_ring_2d(r) for r in poly]
            for poly in geom["coordinates"]
            if _is_meaningful(poly)
        ]
        if not kept:
            kept = [[_ring_2d(r) for r in geom["coordinates"][0]]]
        if len(kept) == 1:
            return {"type": "Polygon", "coordinates": kept[0]}
        return {"type": "MultiPolygon", "coordinates": kept}
    return geom


def bbox_of(geom):
    coords = []
    if geom["type"] == "Polygon":
        for r in geom["coordinates"]:
            coords.extend(r)
    else:
        for poly in geom["coordinates"]:
            for r in poly:
                coords.extend(r)
    lons, lats = [c[0] for c in coords], [c[1] for c in coords]
    return [min(lons), min(lats), max(lons), max(lats)]


def _feature(cid, name, geom):
    cg = clean_geom(geom)
    bb = bbox_of(cg)
    cen = shape(cg).centroid
    return {
        "type": "Feature",
        "properties": {
            "id": cid,
            "name": name,
            "kind": "country",
            "centroid": [round(cen.x, 4), round(cen.y, 4)],
            "bbox": [round(v, 6) for v in bb],
            "labelAnchor": LABEL_ANCHORS[cid],
        },
        "geometry": cg,
    }


# -- Main ---------------------------------------------------------------------

def main():
    # Validate the NI district mapping is a clean partition before network work.
    seen = {}
    for cid, info in NI_COUNTIES.items():
        for code in info["districts"]:
            if code in seen:
                sys.exit(f"district {code} assigned to both {seen[code]} and {cid}")
            seen[code] = cid

    print("Downloading Natural Earth admin-1 data (~7 MB)...")
    try:
        with urlopen(NE_URL, timeout=120) as resp:
            ne = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    # Collect ROI features grouped by traditional county code, NI district
    # geometries by code, and Great Britain (all GBR except NI) as backdrop.
    roi_parts = {}       # IE code -> [geom, ...]
    ni_by_iso = {}       # GB district code -> geom
    ni_isos = set()
    gb_backdrop = []
    for feat in ne["features"]:
        props = feat.get("properties", {})
        a3 = props.get("adm0_a3")
        geom = feat.get("geometry")
        if not geom:
            continue
        if a3 == "IRL":
            code = props.get("iso_3166_2")
            roi_parts.setdefault(code, []).append(shape(geom))
        elif a3 == "GBR":
            if props.get("region") == NI_REGION:
                code = props.get("iso_3166_2")
                if not code:
                    continue
                ni_isos.add(code)
                ni_by_iso[code] = shape(geom)
            else:
                gb_backdrop.append(shape(geom))

    # Coverage assertions: ROI codes and NI districts match our config exactly.
    roi_missing = sorted(set(roi_parts) - set(ROI_COUNTIES))
    roi_unknown = sorted(set(ROI_COUNTIES) - set(roi_parts))
    ni_missing = sorted(ni_isos - set(seen))
    ni_unknown = sorted(set(seen) - ni_isos)
    problems = []
    if roi_missing:
        problems.append(f"ROI codes present in NE but not named: {roi_missing}")
    if roi_unknown:
        problems.append(f"ROI_COUNTIES references absent codes: {roi_unknown}")
    if ni_missing:
        problems.append(f"NI districts present in NE but unassigned: {ni_missing}")
    if ni_unknown:
        problems.append(f"NI_COUNTIES references absent districts: {ni_unknown}")
    if problems:
        for p in problems:
            print(f"  ✗ {p}", file=sys.stderr)
        sys.exit(1)

    features = []

    # Republic of Ireland — 26 traditional counties (dissolve by ISO code).
    for iso, (cid, name) in ROI_COUNTIES.items():
        merged = unary_union(roi_parts[iso])
        features.append(_feature(cid, name, mapping(merged)))
        print(f"  + {name} ({cid}) — {len(roi_parts[iso])} NE part(s)")

    # Northern Ireland — 6 traditional counties (best-fit district dissolve).
    for cid, info in NI_COUNTIES.items():
        merged = unary_union([ni_by_iso[code] for code in info["districts"]])
        features.append(_feature(cid, info["name"], mapping(merged)))
        print(f"  + {info['name']} ({cid}) — {len(info['districts'])} district(s)")

    # Neutral backdrop: Great Britain (not quizzed, not labelled, not a distractor).
    if not gb_backdrop:
        sys.exit("Great Britain backdrop has no source geometry")
    merged = unary_union(gb_backdrop)
    cg = clean_geom(mapping(merged))
    bb = bbox_of(cg)
    cen = shape(cg).centroid
    features.append({
        "type": "Feature",
        "properties": {
            "id": "GB-GRB",
            "name": "Great Britain",
            "kind": "backdrop",
            "centroid": [round(cen.x, 4), round(cen.y, 4)],
            "bbox": [round(v, 6) for v in bb],
        },
        "geometry": cg,
    })
    print("  · Great Britain (GB-GRB) — backdrop")

    coll = {"type": "FeatureCollection", "features": features}
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    write_geojson(coll, os.path.abspath(OUTPUT))
    total = len(ROI_COUNTIES) + len(NI_COUNTIES)
    print(f"\nWrote {total} counties ({len(ROI_COUNTIES)} ROI + {len(NI_COUNTIES)} NI) + 1 backdrop to {OUTPUT}")


if __name__ == "__main__":
    main()
