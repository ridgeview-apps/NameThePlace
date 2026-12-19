#!/usr/bin/env python3
"""
French Guiana is split from France so the South America course can hide just the
`GUF` background shape.

Natural Earth quirks handled by the renderer, not here: Antarctica reaches lat -90,
which MapProjection clamps, and Russia and Fiji cross the antimeridian, which
MapView.addRing breaks the path at.
"""

import json, os
from urllib.request import urlopen
from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.abspath(
    os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Basemap/world-land.geojson")
)

# A pinned tag, not a moving ref like "master": verify_data.py byte-compares the
# regenerated output against the committed copy, so the source must not change.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_110m_admin_0_countries.geojson"
)


# Natural Earth ADM0_A3 codes that differ from the ISO alpha-3 codes used by the
# course place datasets. Keep in sync with any id_overrides in the course generators.
ADM0_A3_TO_ISO = {
    "PSX": "PSE",  # Palestine
    "SDS": "SSD",  # South Sudan
}


def _get(props, *keys, default=None):
    for k in keys:
        v = props.get(k)
        if v is not None and v != "" and v != "-99" and v != -99:
            return v
    return default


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


def geometry_from_polygons(polygons):
    if len(polygons) == 1:
        return {"type": "Polygon", "coordinates": polygons[0]}
    return {"type": "MultiPolygon", "coordinates": polygons}


def is_french_guiana_polygon(polygon):
    bb = bbox_of({"type": "Polygon", "coordinates": polygon})
    lon = (bb[0] + bb[2]) / 2
    lat = (bb[1] + bb[3]) / 2
    return -56.0 <= lon <= -50.0 and 0.0 <= lat <= 8.0


def feature_for(aid, name, geom, centroid=None):
    bb = bbox_of(geom)
    if centroid is None:
        centroid = [round((bb[0] + bb[2]) / 2, 4), round((bb[1] + bb[3]) / 2, 4)]

    return {
        "type": "Feature",
        "properties": {
            "id": aid,
            "name": name,
            "kind": "country",
            "centroid": centroid,
            "bbox": [round(v, 6) for v in bb],
        },
        "geometry": geom,
    }


def split_french_guiana(aid, geom):
    if aid != "FRA" or geom["type"] != "MultiPolygon":
        return geom, None

    france_polygons = []
    french_guiana_polygons = []
    for polygon in geom["coordinates"]:
        if is_french_guiana_polygon(polygon):
            french_guiana_polygons.append(polygon)
        else:
            france_polygons.append(polygon)

    if not france_polygons or not french_guiana_polygons:
        return geom, None

    return (
        geometry_from_polygons(france_polygons),
        geometry_from_polygons(french_guiana_polygons),
    )


def main():
    print(f"Downloading Natural Earth 110m admin-0 countries (~1 MB)…")
    try:
        with urlopen(NE_URL, timeout=60) as resp:
            raw = json.load(resp)
    except Exception as e:
        raise SystemExit(f"Download failed: {e}")

    features = []
    for feat in raw["features"]:
        p = feat.get("properties", {})
        geom = feat.get("geometry")
        if not geom:
            continue

        aid = _get(p, "ADM0_A3", "adm0_a3")
        if not aid:
            continue
        # Without the ISO code, GameStore.filteredBackgroundPlaces can't drop this
        # coarse shape, and it shows through the translucent course fill.
        aid = ADM0_A3_TO_ISO.get(aid, aid)

        cg = clean_geom(geom)
        cg, french_guiana_geom = split_french_guiana(aid, cg)
        bb = bbox_of(cg)

        name = _get(p, "ADMIN", "admin", "NAME", "name", default=aid)

        # Natural Earth's LABEL_X/LABEL_Y are hand-placed, but some features have 0.0.
        lx = _get(p, "LABEL_X", "label_x")
        ly = _get(p, "LABEL_Y", "label_y")
        if lx and ly and lx != 0.0 and ly != 0.0:
            centroid = [round(float(lx), 4), round(float(ly), 4)]
        else:
            centroid = [round((bb[0] + bb[2]) / 2, 4), round((bb[1] + bb[3]) / 2, 4)]

        features.append(feature_for(aid, name, cg, centroid))
        if french_guiana_geom:
            features.append(feature_for("GUF", "French Guiana", french_guiana_geom))

    if not features:
        raise SystemExit("No features generated.")

    write_geojson({"type": "FeatureCollection", "features": features}, OUTPUT)
    print(f"Wrote {len(features)} features → {OUTPUT}")
    print("Rebuild in Xcode to pick up the updated geometry.")


if __name__ == "__main__":
    main()
