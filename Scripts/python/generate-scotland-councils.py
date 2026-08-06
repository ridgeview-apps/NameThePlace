#!/usr/bin/env python3
"""
Generates Resources/Subnational/scotland-councils-places.geojson from Natural Earth 10m
admin-1 data: Scotland's 32 council areas, plus neutral backdrop land.

Natural Earth ships Scotland as exactly its 32 council areas (the current
unitary local authorities), keyed on `iso_3166_2`. Unlike the English and Welsh
packs there is NO dissolve step — each council area is emitted as-is; the only
processing is 2-D flattening, 6-dp rounding and tiny-islet removal, matching the
other UK packs so borders stay bit-for-bit consistent with the backdrops.

Scotland is identified as "every GBR region that isn't England, Wales or
Northern Ireland", so a new Natural Earth region name can't silently drop
Scottish territory. Display names are taken from the SCOTLAND dict below (not
Natural Earth's `name`), which fixes NE's "North Ayshire" typo and prefers the
common forms "Perth and Kinross" and "Western Isles".

Requires: Python 3.6+, Shapely, internet connection (~7 MB one-time download)
Usage:    uv run --project Scripts/python python Scripts/python/generate-scotland-councils.py
"""

import json, os, sys
from urllib.request import urlopen

from shapely.geometry import shape, mapping
from shapely.ops import unary_union

from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/scotland-councils-places.geojson")

# Pinned Natural Earth release. Do NOT use a moving ref (e.g. "master"): the
# generated GeoJSON is committed, and verify_data.py regenerates and byte-compares
# against it, so the source must be immutable for the check to be meaningful.
# Bump this tag deliberately, then regenerate and commit the resulting data.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_10m_admin_1_states_provinces.geojson"
)

# GBR regions that make up England / Wales / Northern Ireland. Everything else
# under GBR is Scotland (the quizzed set); the first two also seed backdrops.
ENGLAND_REGIONS = {
    "East", "East Midlands", "Greater London", "North East", "North West",
    "South East", "South West", "West Midlands", "Yorkshire and the Humber",
}
WALES_REGIONS = {"East Wales", "West Wales and the Valleys"}
NI_REGIONS = {"Northern Ireland"}

# Scotland's 32 council areas → display name, keyed by ISO 3166-2:GB code. The
# script asserts this is exactly the set of non-England/Wales/NI GBR units NE
# ships (no missing, no unknown). Names are chosen here rather than read from NE.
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

# Short in-app IDs (the ISO code without the "GB-" prefix). Unique within the
# file; used as place ids in the course JSON and route trail.
def _place_id(iso):
    return iso[3:]


# Human-curated visual label centres (on-land, checked against each area's own
# geometry). Council areas can be multi-part (islands) or concave, so an
# algorithmic centroid may fall in the sea; these are used for the map label and
# the route trail node.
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

# Minimum bbox span (degrees, both axes) for a MultiPolygon part to be kept.
# Removes tiny offshore islets that are invisible at quiz-game zoom levels while
# retaining meaningful islands (Orkney, Shetland and the Western Isles clear it).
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
    No simplification — council-area borders keep the original Natural Earth
    vertices so they fit the backdrops without gaps or overlaps.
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


# -- Main ---------------------------------------------------------------------

def main():
    print("Downloading Natural Earth admin-1 data (~7 MB)...")
    try:
        with urlopen(NE_URL, timeout=120) as resp:
            ne = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    # Index Scottish council-area geometries by ISO code, and gather the
    # surrounding land into backdrop groups so England, Wales and the island of
    # Ireland still render as neutral context (the coarse 110m GBR/IRL world-land
    # shapes are excluded by the course so they don't bleed past the detailed
    # Scottish coastline). Backdrops are dissolved from the same admin-1 layer as
    # the council areas, so they share exact border vertices with Scotland — no
    # gap along the Scotland–England border.
    #
    # Ireland is deliberately a single backdrop dissolved from BOTH Northern
    # Ireland (GBR) and the Republic (IRL), matching the other UK packs.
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
            # Everything else under GBR is Scotland (the quizzed set).
            code = props.get("iso_3166_2")
            if not code:
                continue
            scottish_isos.add(code)
            by_iso[code] = shape(geom)

    # Coverage assertion: the NE Scottish set matches SCOTLAND exactly.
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

    # Neutral backdrop land (not quizzed, not labelled, not a distractor).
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
