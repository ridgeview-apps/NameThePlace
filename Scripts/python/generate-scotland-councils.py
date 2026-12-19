#!/usr/bin/env python3
"""
Natural Earth ships Scotland as exactly its 32 council areas, so there's no dissolve
step. Scotland is every GBR region that isn't England, Wales or Northern Ireland, so
a new Natural Earth region name can't silently drop Scottish territory. Display names
come from SCOTLAND, not NE's `name`, which has a "North Ayshire" typo.
"""

import json, os, sys
from urllib.request import urlopen

from shapely.geometry import shape, mapping
from shapely.ops import unary_union

from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/scotland-councils-places.geojson")

# A pinned tag, not a moving ref like "master": verify_data.py byte-compares the
# regenerated output against the committed copy, so the source must not change.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_10m_admin_1_states_provinces.geojson"
)

# Every other GBR region is Scotland.
ENGLAND_REGIONS = {
    "East", "East Midlands", "Greater London", "North East", "North West",
    "South East", "South West", "West Midlands", "Yorkshire and the Humber",
}
WALES_REGIONS = {"East Wales", "West Wales and the Valleys"}
NI_REGIONS = {"Northern Ireland"}

# Keyed by ISO 3166-2:GB code; main() asserts this matches NE's Scottish set exactly.
SCOTLAND = {
    "GB-ABD": "Aberdeenshire",
    "GB-ABE": "Aberdeen",
    "GB-AGB": "Argyll and Bute",
    "GB-ANS": "Angus",
    "GB-CLK": "Clackmannanshire",
    "GB-DGY": "Dumfries and Galloway",
    "GB-DND": "Dundee",
    "GB-EAY": "East Ayrshire",
    "GB-EDH": "Edinburgh",
    "GB-EDU": "East Dunbartonshire",
    "GB-ELN": "East Lothian",
    "GB-ELS": "Western Isles",
    "GB-ERW": "East Renfrewshire",
    "GB-FAL": "Falkirk",
    "GB-FIF": "Fife",
    "GB-GLG": "Glasgow",
    "GB-HLD": "Highland",
    "GB-IVC": "Inverclyde",
    "GB-MLN": "Midlothian",
    "GB-MRY": "Moray",
    "GB-NAY": "North Ayrshire",
    "GB-NLK": "North Lanarkshire",
    "GB-ORK": "Orkney",
    "GB-PKN": "Perth and Kinross",
    "GB-RFW": "Renfrewshire",
    "GB-SAY": "South Ayrshire",
    "GB-SCB": "Scottish Borders",
    "GB-SLK": "South Lanarkshire",
    "GB-STG": "Stirling",
    "GB-WDU": "West Dunbartonshire",
    "GB-WLN": "West Lothian",
    "GB-ZET": "Shetland",
}

def _place_id(iso):
    return iso[3:]


LABEL_ANCHORS = {
    "GB-ABD": [-2.60, 57.30],
    "GB-ABE": [-2.15, 57.15],
    "GB-AGB": [-5.30, 56.25],
    "GB-ANS": [-2.90, 56.75],
    "GB-CLK": [-3.75, 56.13],
    "GB-DGY": [-3.90, 55.10],
    "GB-DND": [-2.97, 56.47],
    "GB-EAY": [-4.25, 55.45],
    "GB-EDH": [-3.20, 55.93],
    "GB-EDU": [-4.20, 55.95],
    "GB-ELN": [-2.75, 55.95],
    "GB-ELS": [-6.60, 58.15],
    "GB-ERW": [-4.33, 55.75],
    "GB-FAL": [-3.78, 56.00],
    "GB-FIF": [-3.15, 56.25],
    "GB-GLG": [-4.25, 55.86],
    "GB-HLD": [-4.80, 57.45],
    "GB-IVC": [-4.75, 55.92],
    "GB-MLN": [-3.10, 55.83],
    "GB-MRY": [-3.30, 57.50],
    "GB-NAY": [-4.70, 55.70],
    "GB-NLK": [-3.95, 55.87],
    "GB-ORK": [-2.95, 59.00],
    "GB-PKN": [-3.70, 56.60],
    "GB-RFW": [-4.55, 55.85],
    "GB-SAY": [-4.65, 55.35],
    "GB-SCB": [-2.80, 55.55],
    "GB-SLK": [-3.85, 55.60],
    "GB-STG": [-4.20, 56.20],
    "GB-WDU": [-4.58, 55.95],
    "GB-WLN": [-3.55, 55.90],
    "GB-ZET": [-1.25, 60.30],
}

# In degrees, on both axes. Orkney, Shetland and the Western Isles must clear it.
MIN_PART_BBOX = 0.015


# -- Geometry helpers ---------------------------------------------------------

def _ring_2d(ring):
    return [[round(c[0], 6), round(c[1], 6)] for c in ring]


def _is_meaningful(poly_coords):
    ext = poly_coords[0]
    lons = [c[0] for c in ext]
    lats = [c[1] for c in ext]
    return (max(lons) - min(lons)) >= MIN_PART_BBOX and (max(lats) - min(lats)) >= MIN_PART_BBOX


def clean_geom(geom):
    """Drops tiny MultiPolygon parts; see MIN_PART_BBOX."""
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


# -- Main ---------------------------------------------------------------------

def main():
    print("Downloading Natural Earth admin-1 data (~7 MB)...")
    try:
        with urlopen(NE_URL, timeout=120) as resp:
            ne = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    # Backdrops come from the same admin-1 layer as the council areas, so they share
    # exact border vertices with Scotland. Ireland is one backdrop dissolved from both
    # Northern Ireland (GBR) and the Republic (IRL), as in the other UK packs.
    by_iso = {}
    scottish_isos = set()
    backdrop_geoms = {"GB-ENG": [], "GB-WLS": [], "IE-ISL": []}
    for feat in ne["features"]:
        props = feat.get("properties", {})
        a3 = props.get("adm0_a3")
        geom = feat.get("geometry")
        if not geom:
            continue
        if a3 == "IRL":
            backdrop_geoms["IE-ISL"].append(shape(geom))
            continue
        if a3 != "GBR":
            continue
        region = props.get("region")
        if region in ENGLAND_REGIONS:
            backdrop_geoms["GB-ENG"].append(shape(geom))
        elif region in WALES_REGIONS:
            backdrop_geoms["GB-WLS"].append(shape(geom))
        elif region in NI_REGIONS:
            backdrop_geoms["IE-ISL"].append(shape(geom))
        else:
            code = props.get("iso_3166_2")
            if not code:
                continue
            scottish_isos.add(code)
            by_iso[code] = shape(geom)

    mapped = set(SCOTLAND)
    missing_from_map = sorted(scottish_isos - mapped)
    unknown_in_map = sorted(mapped - scottish_isos)
    if missing_from_map:
        print(f"  ✗ Scottish council areas not named in SCOTLAND: {missing_from_map}", file=sys.stderr)
    if unknown_in_map:
        print(f"  ✗ SCOTLAND references unknown/absent codes: {unknown_in_map}", file=sys.stderr)
    if missing_from_map or unknown_in_map:
        sys.exit(1)

    features = []
    for iso in SCOTLAND:
        cg = clean_geom(mapping(by_iso[iso]))
        bb = bbox_of(cg)
        cen = shape(cg).centroid
        features.append({
            "type": "Feature",
            "properties": {
                "id": _place_id(iso),
                "name": SCOTLAND[iso],
                "kind": "country",
                "centroid": [round(cen.x, 4), round(cen.y, 4)],
                "bbox": [round(v, 6) for v in bb],
                "labelAnchor": LABEL_ANCHORS[iso],
            },
            "geometry": cg,
        })
        print(f"  + {SCOTLAND[iso]} ({_place_id(iso)})")

    backdrop_names = {"GB-ENG": "England", "GB-WLS": "Wales", "IE-ISL": "Ireland"}
    for bid, name in backdrop_names.items():
        parts = backdrop_geoms[bid]
        if not parts:
            sys.exit(f"backdrop {bid} ({name}) has no source geometry")
        merged = unary_union(parts)
        cg = clean_geom(mapping(merged))
        bb = bbox_of(cg)
        cen = shape(cg).centroid
        features.append({
            "type": "Feature",
            "properties": {
                "id": bid,
                "name": name,
                "kind": "backdrop",
                "centroid": [round(cen.x, 4), round(cen.y, 4)],
                "bbox": [round(v, 6) for v in bb],
            },
            "geometry": cg,
        })
        print(f"  · {name} ({bid}) — backdrop")

    coll = {"type": "FeatureCollection", "features": features}
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    write_geojson(coll, os.path.abspath(OUTPUT))
    print(f"\nWrote {len(SCOTLAND)} council areas + {len(backdrop_names)} backdrops to {OUTPUT}")


if __name__ == "__main__":
    main()
