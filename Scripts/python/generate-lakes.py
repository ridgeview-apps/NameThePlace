#!/usr/bin/env python3
"""
Generates lakes.geojson — the inland-water context layer.

Downloads Natural Earth 50m lakes, keeps only water bodies whose largest
exterior ring exceeds MIN_AREA_DEG2 (dropping the hundreds of small reservoirs
and ponds that would clutter the map at course zoom levels), strips all
properties except those PlaceLoader needs (id, name, kind, centroid, bbox), and
writes the result to NameThePlace/Resources/Basemap/lakes.geojson.

The layer is rendered as an ocean-coloured overlay on top of both the land
background and the highlighted course fills, so a lake straddling borders (the
Great Lakes, Lake Victoria, Lake Chad) needs no per-country handling.

Known omission: the Caspian Sea is absent because Natural Earth classifies it as
ocean, not a lake — it is not present in the source dataset.

Usage:
    python3 Scripts/python/generate-lakes.py
"""

import json, os
from urllib.request import urlopen
from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.abspath(
    os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Basemap/lakes.geojson")
)

# Pinned Natural Earth release. Do NOT use a moving ref (e.g. "master"): the
# generated GeoJSON is committed, and verify_data.py regenerates and byte-compares
# against it, so the source must be immutable for the check to be meaningful.
# Bump this tag deliberately, then regenerate and commit the resulting data.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_50m_lakes.geojson"
)

# Minimum largest-ring area (square degrees) for a lake to be kept. ~0.1 deg² is
# roughly a 30 km water body — large enough to read at continental zoom. This
# keeps recognisable lakes (Lake Chad, the East African rift lakes, Great Salt
# Lake) while dropping ponds and minor reservoirs. Tune this single constant to
# add or remove map detail.
MIN_AREA_DEG2 = 0.1


def _ring_2d(ring):
    return [[round(c[0], 6), round(c[1], 6)] for c in ring]


def clean_geom(geom):
    """Strip 3-D coordinates; keep polygon structure intact."""
    t = geom["type"]
    if t == "Polygon":
        return {"type": "Polygon", "coordinates": [_ring_2d(r) for r in geom["coordinates"]]}
    if t == "MultiPolygon":
        polys = [[_ring_2d(r) for r in poly] for poly in geom["coordinates"]]
        return {"type": "MultiPolygon", "coordinates": polys}
    return geom


def _ring_area(ring):
    """Absolute planar (shoelace) area of a closed ring, in square degrees."""
    total = 0.0
    for i in range(len(ring) - 1):
        x1, y1 = ring[i]
        x2, y2 = ring[i + 1]
        total += x1 * y2 - x2 * y1
    return abs(total) / 2.0


def largest_ring_area(geom):
    """Area of the biggest exterior ring — a lake's single largest basin."""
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
