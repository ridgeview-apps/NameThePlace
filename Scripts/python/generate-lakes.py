#!/usr/bin/env python3
"""
The Caspian Sea is missing because Natural Earth classes it as ocean, so it isn't in
the lakes dataset.
"""

import json, os
from urllib.request import urlopen
from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.abspath(
    os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Basemap/lakes.geojson")
)

# A pinned tag, not a moving ref like "master": verify_data.py byte-compares the
# regenerated output against the committed copy, so the source must not change.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_50m_lakes.geojson"
)

# In square degrees, of a lake's largest exterior ring. 0.1 is roughly a 30 km lake.
MIN_AREA_DEG2 = 0.1


def _ring_2d(ring):
    return [[round(c[0], 6), round(c[1], 6)] for c in ring]


def clean_geom(geom):
    t = geom["type"]
    if t == "Polygon":
        return {"type": "Polygon", "coordinates": [_ring_2d(r) for r in geom["coordinates"]]}
    if t == "MultiPolygon":
        polys = [[_ring_2d(r) for r in poly] for poly in geom["coordinates"]]
        return {"type": "MultiPolygon", "coordinates": polys}
    return geom


def _ring_area(ring):
    """Planar area in square degrees."""
    total = 0.0
    for i in range(len(ring) - 1):
        x1, y1 = ring[i]
        x2, y2 = ring[i + 1]
        total += x1 * y2 - x2 * y1
    return abs(total) / 2.0


def largest_ring_area(geom):
    if geom["type"] == "Polygon":
        return _ring_area(geom["coordinates"][0]) if geom["coordinates"] else 0.0
    return max((_ring_area(poly[0]) for poly in geom["coordinates"] if poly), default=0.0)


def bbox_of(geom):
    coords = []
    if geom["type"] == "Polygon":
        for r in geom["coordinates"]:
            coords.extend(r)
    else:
        for poly in geom["coordinates"]:
            for r in poly:
                coords.extend(r)
    lons = [c[0] for c in coords]
    lats = [c[1] for c in coords]
    return [min(lons), min(lats), max(lons), max(lats)]


def _name(props):
    for key in ("name", "name_en"):
        v = props.get(key)
        if v:
            return v
    return "Lake"


def feature_for(lake_id, name, geom):
    bb = bbox_of(geom)
    centroid = [round((bb[0] + bb[2]) / 2, 4), round((bb[1] + bb[3]) / 2, 4)]
    return {
        "type": "Feature",
        "properties": {
            "id": lake_id,
            "name": name,
            "kind": "lake",
            "centroid": centroid,
            "bbox": [round(v, 6) for v in bb],
        },
        "geometry": geom,
    }


def main():
    print("Downloading Natural Earth 50m lakes (~1 MB)…")
    try:
        with urlopen(NE_URL, timeout=60) as resp:
            raw = json.load(resp)
    except Exception as e:
        raise SystemExit(f"Download failed: {e}")

    features = []
    for feat in raw["features"]:
        geom = feat.get("geometry")
        if not geom:
            continue
        cg = clean_geom(geom)
        if largest_ring_area(cg) < MIN_AREA_DEG2:
            continue
        # ne_id is a stable unique integer per Natural Earth feature; prefixing
        # keeps lake ids from ever colliding with country ids elsewhere.
        ne_id = feat["properties"].get("ne_id")
        if ne_id is None:
            continue
        features.append(feature_for(f"lake-{ne_id}", _name(feat["properties"]), cg))

    if not features:
        raise SystemExit("No features generated.")

    write_geojson({"type": "FeatureCollection", "features": features}, OUTPUT)
    print(f"Wrote {len(features)} lakes → {OUTPUT}")
    print("Rebuild in Xcode to pick up the updated geometry.")


if __name__ == "__main__":
    main()
