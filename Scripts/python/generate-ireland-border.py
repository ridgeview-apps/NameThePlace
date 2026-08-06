#!/usr/bin/env python3
"""
Generates Resources/Subnational/ireland-border.geojson: the Republic of Ireland / Northern
Ireland land border, as a single MultiLineString drawn as a dashed overlay on
the "Counties of Ireland" course.

The border is derived the same way — and from the same pinned Natural Earth
release — as generate-ireland-counties.py, so it sits exactly on the shared edge
of the county polygons: dissolve the 6 NI counties into one area and the 26 ROI
counties into another, then intersect the two areas. Because the interiors are
disjoint and the two areas are edge-adjacent, that intersection is the 1-D land
boundary between them (Lough Foyle in the north-west to Carlingford Lough in the
east). The NI/ROI county membership is imported from the counties generator so
the two files can never disagree about which counties are in which jurisdiction.

Requires: Python 3.6+, Shapely, internet connection (~7 MB one-time download)
Usage:    uv run --project Scripts/python python Scripts/python/generate-ireland-border.py
"""

import importlib.util, json, os, sys
from urllib.request import urlopen

from shapely.geometry import shape, mapping
from shapely.ops import unary_union, linemerge

from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/ireland-border.geojson")


def _counties_module():
    """Load the sibling counties generator to reuse its ROI/NI membership + NE ref."""
    spec = importlib.util.spec_from_file_location(
        "gen_ireland_counties", os.path.join(SCRIPT_DIR, "generate-ireland-counties.py")
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _round_line(coords):
    """Strip elevation; round to 6 decimal places to match the county vertices."""
    return [[round(c[0], 6), round(c[1], 6)] for c in coords]


def main():
    counties = _counties_module()
    roi_codes = set(counties.ROI_COUNTIES)
    ni_districts = {code for info in counties.NI_COUNTIES.values() for code in info["districts"]}

    print("Downloading Natural Earth admin-1 data (~7 MB)...")
    try:
        with urlopen(counties.NE_URL, timeout=120) as resp:
            ne = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    roi_parts, ni_parts = [], []
    for feat in ne["features"]:
        props = feat.get("properties", {})
        geom = feat.get("geometry")
        if not geom:
            continue
        a3 = props.get("adm0_a3")
        if a3 == "IRL" and props.get("iso_3166_2") in roi_codes:
            roi_parts.append(shape(geom))
        elif a3 == "GBR" and props.get("iso_3166_2") in ni_districts:
            ni_parts.append(shape(geom))

    if not roi_parts or not ni_parts:
        sys.exit("missing ROI or NI source geometry for the border")

    border = unary_union(ni_parts).intersection(unary_union(roi_parts))
    if border.is_empty:
        sys.exit("NI and ROI do not share a boundary — border is empty")

    merged = linemerge(border)
    lines = list(merged.geoms) if merged.geom_type == "MultiLineString" else [merged]
    coordinates = [_round_line(line.coords) for line in lines]

    xs = [c[0] for line in coordinates for c in line]
    ys = [c[1] for line in coordinates for c in line]
    coll = {
        "type": "FeatureCollection",
        "features": [{
            "type": "Feature",
            "properties": {
                "id": "IE-GB-BORDER",
                "name": "Republic of Ireland – Northern Ireland border",
                "kind": "border",
                "bbox": [round(min(xs), 6), round(min(ys), 6), round(max(xs), 6), round(max(ys), 6)],
            },
            "geometry": {"type": "MultiLineString", "coordinates": coordinates},
        }],
    }
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    write_geojson(coll, os.path.abspath(OUTPUT))
    pts = sum(len(line) for line in coordinates)
    print(f"Wrote border ({len(coordinates)} line(s), {pts} points) to {OUTPUT}")


if __name__ == "__main__":
    main()
