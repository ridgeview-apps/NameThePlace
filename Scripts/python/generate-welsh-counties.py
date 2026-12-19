#!/usr/bin/env python3
"""
Generates Resources/Subnational/welsh-counties-places.geojson from Natural Earth 10m
admin-1 data by dissolving principal areas into the 8 preserved counties.

Natural Earth ships Wales as 22 principal areas (unitary authorities — the
current local-government units), NOT as the preserved counties used for
ceremonial (Lieutenancy) purposes. The 8 preserved counties are aggregations of
those principal areas — e.g. Clwyd is 4 principal areas, Gwent is 5. So each
preserved county here is built by unioning its member principal areas with
Shapely `unary_union`.

The 22→8 mapping follows the Preserved Counties (Amendment to Boundaries)
(Wales) Order 2003, which redrew the preserved counties to contain only whole
principal areas (previously Conwy and Caerphilly straddled two preserved
counties). See legislation.gov.uk/wsi/2003/974.

Because every member principal area comes from the same topologically-consistent
Natural Earth layer, the dissolved county boundary reuses the original principal
area vertices. Adjacent preserved counties therefore share bit-for-bit identical
border coordinates (after identical 6-dp rounding), satisfying the topology rule
in docs/decisions.md — no gaps or overlaps during the pulse animation. No polygon
simplification is applied; the Swift load-time LOD tiers handle overview zoom.

Principal areas are keyed on `iso_3166_2` (the authoritative GSS-derived code),
NOT on `name`. The script validates that every Welsh principal area is assigned
to exactly one preserved county.

Requires: Python 3.6+, Shapely, internet connection (~7 MB one-time download)
Usage:    uv run --project Scripts/python python Scripts/python/generate-welsh-counties.py
"""

import json, os, sys
from urllib.request import urlopen

from shapely.geometry import shape, mapping
from shapely.ops import unary_union

from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/welsh-counties-places.geojson")

# Pinned Natural Earth release. Do NOT use a moving ref (e.g. "master"): the
# generated GeoJSON is committed, and verify_data.py regenerates and byte-compares
# against it, so the source must be immutable for the check to be meaningful.
# Bump this tag deliberately, then regenerate and commit the resulting data.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_10m_admin_1_states_provinces.geojson"
)

# Natural Earth `region` values that make up Wales (the quizzed set).
WALES_REGIONS = {"East Wales", "West Wales and the Valleys"}

# Natural Earth `region` values that make up England. Used to build the England
# backdrop (see below) and, by exclusion, to identify the Scottish regions.
ENGLAND_REGIONS = {
    "East", "East Midlands", "Greater London", "North East", "North West",
    "South East", "South West", "West Midlands", "Yorkshire and the Humber",
}
NI_REGIONS = {"Northern Ireland"}

# The 8 preserved counties of Wales → member principal areas by ISO 3166-2:GB
# code. Every Welsh principal area appears in exactly one county (validated
# below). Composition per the 2003 amendment order.
COUNTIES = {
    "CWD": {"name": "Clwyd",           "iso": ["GB-DEN", "GB-FLN", "GB-WRX", "GB-CWY"]},
    "DYF": {"name": "Dyfed",           "iso": ["GB-CMN", "GB-CGN", "GB-PEM"]},
    "GWT": {"name": "Gwent",           "iso": ["GB-MON", "GB-BGW", "GB-TOF", "GB-NWP", "GB-CAY"]},
    "GWY": {"name": "Gwynedd",         "iso": ["GB-AGY", "GB-GWN"]},
    "MGL": {"name": "Mid Glamorgan",   "iso": ["GB-BGE", "GB-MTY", "GB-RCT"]},
    "PWS": {"name": "Powys",           "iso": ["GB-POW"]},
    "SGL": {"name": "South Glamorgan", "iso": ["GB-CRF", "GB-VGL"]},
    "WGL": {"name": "West Glamorgan",  "iso": ["GB-NTL", "GB-SWA"]},
}

# Human-curated visual label centres (on-land, checked against each county's own
# geometry). Preserved counties can be concave/multi-part, so an algorithmic
# centroid may fall in the sea or a neighbour; these are used for the map label
# and the route trail node.
LABEL_ANCHORS = {
    "CWD": [-3.25, 53.10],
    "DYF": [-4.30, 51.95],
    "GWT": [-3.00, 51.68],
    "GWY": [-3.95, 52.90],
    "MGL": [-3.45, 51.65],
    "PWS": [-3.35, 52.35],
    "SGL": [-3.35, 51.45],
    "WGL": [-3.75, 51.70],
}

# Minimum bbox span (degrees, both axes) for a MultiPolygon part to be kept.
# Removes tiny offshore islets that are invisible at quiz-game zoom levels while
# retaining meaningful islands (Anglesey is ~0.3° and comfortably clears this).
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
    No simplification — dissolved county borders keep the original Natural Earth
    principal-area vertices so adjacent counties fit together without gaps.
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
    # Validate the mapping is a clean partition before any network work.
    seen = {}
    for cid, info in COUNTIES.items():
        for code in info["iso"]:
            if code in seen:
                sys.exit(f"iso {code} assigned to both {seen[code]} and {cid}")
            seen[code] = cid

    print("Downloading Natural Earth admin-1 data (~7 MB)...")
    try:
        with urlopen(NE_URL, timeout=60) as resp:
            ne = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    # Index Welsh principal-area geometries by ISO 3166-2 code, and gather the
    # surrounding land into backdrop groups so England, Scotland and the island
    # of Ireland still render as neutral context (the coarse 110m GBR/IRL
    # world-land shapes are excluded by the course so they don't bleed past the
    # detailed Welsh coastline). Backdrops are dissolved from the same admin-1
    # layer as the counties, so they share exact border vertices with Wales — no
    # gap along the Wales–England border. Scotland is "every remaining GBR
    # region", so a new Natural Earth region name can't silently drop territory.
    #
    # Ireland is deliberately a single backdrop dissolved from BOTH Northern
    # Ireland (GBR) and the Republic (IRL): unioning them removes the internal
    # border, matching the English Counties pack.
    by_iso = {}
    welsh_isos = set()
    backdrop_geoms = {"GB-ENG": [], "GB-SCT": [], "IE-ISL": []}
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
        if region in WALES_REGIONS:
            code = props.get("iso_3166_2")
            if not code:
                continue
            welsh_isos.add(code)
            by_iso[code] = shape(geom)
        elif region in ENGLAND_REGIONS:
            backdrop_geoms["GB-ENG"].append(shape(geom))
        elif region in NI_REGIONS:
            # Northern Ireland folds into the single island-of-Ireland backdrop.
            backdrop_geoms["IE-ISL"].append(shape(geom))
        else:
            backdrop_geoms["GB-SCT"].append(shape(geom))

    # Coverage assertion: every Welsh principal area is mapped exactly once, and
    # no county references a code Natural Earth didn't provide.
    mapped = set(seen)
    missing_from_map = sorted(welsh_isos - mapped)
    unknown_in_map = sorted(mapped - welsh_isos)
    if missing_from_map:
        print(f"  ✗ Welsh principal areas not assigned to any county: {missing_from_map}", file=sys.stderr)
    if unknown_in_map:
        print(f"  ✗ Counties reference unknown/absent codes: {unknown_in_map}", file=sys.stderr)
    if missing_from_map or unknown_in_map:
        sys.exit(1)

    features = []
    for cid, info in COUNTIES.items():
        merged = unary_union([by_iso[code] for code in info["iso"]])
        cg = clean_geom(mapping(merged))
        bb = bbox_of(cg)

        shp = shape(cg)
        cen = shp.centroid
        clon, clat = round(cen.x, 4), round(cen.y, 4)

        features.append({
            "type": "Feature",
            "properties": {
                "id": cid,
                "name": info["name"],
                "kind": "country",
                "centroid": [clon, clat],
                "bbox": [round(v, 6) for v in bb],
                "labelAnchor": LABEL_ANCHORS[cid],
            },
            "geometry": cg,
        })
        print(f"  + {info['name']} ({cid}) — {len(info['iso'])} principal area(s)")

    # Neutral backdrop land (not quizzed, not labelled, not a distractor).
    backdrop_names = {"GB-ENG": "England", "GB-SCT": "Scotland", "IE-ISL": "Ireland"}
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
    print(f"\nWrote {len(COUNTIES)} preserved counties + {len(backdrop_names)} backdrops to {OUTPUT}")


if __name__ == "__main__":
    main()
