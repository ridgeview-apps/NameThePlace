#!/usr/bin/env python3
"""
Generates Resources/Subnational/canada-provinces-places.geojson from Natural Earth 10m admin-1 data.

No polygon simplification is applied - shared province/territory borders stay
topologically identical between adjacent regions, so polygons fit together
without gaps or overlaps.

Requires: Python 3.6+, internet connection (~7 MB one-time download)
Usage:    python3 Scripts/python/generate-canada-provinces.py
"""

import json, os, sys
from urllib.request import urlopen
from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/canada-provinces-places.geojson")

# Pinned Natural Earth release. Do NOT use a moving ref (e.g. "master"): the
# generated GeoJSON is committed, and verify_data.py regenerates and byte-compares
# against it, so the source must be immutable for the check to be meaningful.
# Bump this tag deliberately, then regenerate and commit the resulting data.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_10m_admin_1_states_provinces.geojson"
)

# Province/territory name as it appears in Natural Earth -> app metadata.
REGIONS = {
    "Yukon": {
        "id": "YT",
        "labelAnchor": [-136.0, 63.5],
        "capital": "Whitehorse",
        "capCoord": [-135.0568, 60.7212],
    },
    "British Columbia": {
        "id": "BC",
        "labelAnchor": [-125.0, 54.0],
        "capital": "Victoria",
        "capCoord": [-123.3656, 48.4284],
    },
    "Northwest Territories": {
        "id": "NT",
        "labelAnchor": [-120.0, 64.0],
        "capital": "Yellowknife",
        "capCoord": [-114.3718, 62.454],
    },
    "Alberta": {
        "id": "AB",
        "labelAnchor": [-115.0, 55.5],
        "capital": "Edmonton",
        "capCoord": [-113.4938, 53.5461],
    },
    "Saskatchewan": {
        "id": "SK",
        "labelAnchor": [-106.0, 54.0],
        "capital": "Regina",
        "capCoord": [-104.6189, 50.4452],
    },
    "Nunavut": {
        "id": "NU",
        "labelAnchor": [-97.0, 64.0],
        "capital": "Iqaluit",
        "capCoord": [-68.517, 63.7467],
        "capLabelDir": "right",
    },
    "Manitoba": {
        "id": "MB",
        "labelAnchor": [-98.5, 54.5],
        "capital": "Winnipeg",
        "capCoord": [-97.1384, 49.8951],
    },
    "Ontario": {
        "id": "ON",
        "labelAnchor": [-84.5, 50.5],
        "capital": "Toronto",
        "capCoord": [-79.3832, 43.6532],
    },
    "Qu\u00e9bec": {
        "id": "QC",
        "labelAnchor": [-72.0, 52.5],
        "capital": "Quebec City",
        "capCoord": [-71.208, 46.8139],
    },
    "New Brunswick": {
        "id": "NB",
        "labelAnchor": [-66.4, 46.5],
        "capital": "Fredericton",
        "capCoord": [-66.6431, 45.9636],
    },
    "Prince Edward Island": {
        "id": "PE",
        "labelAnchor": [-63.2, 46.35],
        "capital": "Charlottetown",
        "capCoord": [-63.1311, 46.2382],
        "capLabelDir": "right",
    },
    "Nova Scotia": {
        "id": "NS",
        "labelAnchor": [-63.0, 45.0],
        "capital": "Halifax",
        "capCoord": [-63.5752, 44.6488],
    },
    "Newfoundland and Labrador": {
        "id": "NL",
        "labelAnchor": [-56.5, 53.5],
        "capital": "St. John's",
        "capCoord": [-52.7126, 47.5615],
    },
}

# Minimum bbox span (degrees, both axes) for a MultiPolygon part to be kept.
# Removes tiny islands that are invisible at quiz-game zoom levels.
MIN_PART_BBOX = 0.03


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
    No simplification - shared borders remain bit-for-bit identical between
    adjacent provinces/territories so they fit together without gaps or overlaps.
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
        with urlopen(NE_URL, timeout=60) as resp:
            ne = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    features = []
    found = set()

    for feat in ne["features"]:
        props = feat.get("properties", {})
        if props.get("adm0_a3") != "CAN":
            continue
        name = props.get("name", "")
        if name not in REGIONS:
            continue

        info = REGIONS[name]
        region_id = info["id"]
        geom = feat.get("geometry")
        if not geom:
            print(f"  ! {name}: no geometry, skipping", file=sys.stderr)
            continue

        cg = clean_geom(geom)
        bb = bbox_of(cg)

        clon_raw = props.get("longitude")
        clat_raw = props.get("latitude")
        clon = round(float(clon_raw), 4) if clon_raw is not None else round((bb[0] + bb[2]) / 2, 4)
        clat = round(float(clat_raw), 4) if clat_raw is not None else round((bb[1] + bb[3]) / 2, 4)

        features.append({
            "type": "Feature",
            "properties": {
                "id": region_id,
                "name": name,
                "kind": "country",
                "centroid": [clon, clat],
                "bbox": [round(v, 6) for v in bb],
                "labelAnchor": info["labelAnchor"],
            },
            "geometry": cg,
        })

        cc = info["capCoord"]
        cap_props = {
            "id": f"{region_id}-CAP",
            "name": info["capital"],
            "kind": "capital",
            "centroid": cc,
            "bbox": [round(cc[0] - 0.05, 4), round(cc[1] - 0.05, 4),
                     round(cc[0] + 0.05, 4), round(cc[1] + 0.05, 4)],
            "subtitle": name,
        }
        if info.get("capLabelDir"):
            cap_props["labelDirection"] = info["capLabelDir"]
        features.append({
            "type": "Feature",
            "properties": cap_props,
            "geometry": None,
        })
        found.add(name)
        print(f"  + {name} ({region_id})")

    missing = [n for n in REGIONS if n not in found]
    for n in missing:
        print(f"  x {n} - not found in Natural Earth data", file=sys.stderr)
    if missing:
        sys.exit(1)

    coll = {"type": "FeatureCollection", "features": features}
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    write_geojson(coll, OUTPUT)
    print(f"\nWrote {len(features)} features to {OUTPUT}")


if __name__ == "__main__":
    main()
