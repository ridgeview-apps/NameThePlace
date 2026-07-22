#!/usr/bin/env python3
"""
Generates Resources/us-states-places.geojson from Natural Earth 10m admin-1 data.

No polygon simplification is applied — shared state borders stay topologically
identical between adjacent states, so polygons fit together without gaps or
overlaps.

Requires: Python 3.6+, internet connection (~7 MB one-time download)
Usage:    python3 Scripts/generate-us-states.py
"""

import json, os, sys
from urllib.request import urlopen

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../NameThatPlace/Resources/us-states-places.geojson")

NE_URL = (
    "https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    "/master/geojson/ne_10m_admin_1_states_provinces.geojson"
)

# State name as it appears in Natural Earth → app metadata.
STATES = {
    "Maine":         {"id": "ME", "labelAnchor": [-69.0,  45.5],  "capital": "Augusta",    "capCoord": [-69.77, 44.32]},
    "New Hampshire": {"id": "NH", "labelAnchor": [-71.6,  43.7],  "capital": "Concord",    "capCoord": [-71.54, 43.21]},
    "Vermont":       {"id": "VT", "labelAnchor": [-72.65, 44.0],  "capital": "Montpelier", "capCoord": [-72.58, 44.26]},
    "Massachusetts": {"id": "MA", "labelAnchor": [-72.0,  42.4],  "capital": "Boston",     "capCoord": [-71.06, 42.36]},
    "Rhode Island":  {"id": "RI", "labelAnchor": [-71.5,  41.68], "capital": "Providence", "capCoord": [-71.41, 41.82]},
    "Connecticut":   {"id": "CT", "labelAnchor": [-72.7,  41.6],  "capital": "Hartford",   "capCoord": [-72.68, 41.76]},
    "New York":      {"id": "NY", "labelAnchor": [-76.0,  43.2],  "capital": "Albany",     "capCoord": [-73.75, 42.65]},
    "New Jersey":    {"id": "NJ", "labelAnchor": [-74.4,  40.1],  "capital": "Trenton",    "capCoord": [-74.76, 40.22]},
    "Pennsylvania":  {"id": "PA", "labelAnchor": [-77.2,  40.9],  "capital": "Harrisburg", "capCoord": [-76.89, 40.27]},
    "Delaware":      {"id": "DE", "labelAnchor": [-75.5,  39.1],  "capital": "Dover",      "capCoord": [-75.52, 39.16]},
}

# Minimum bbox span (degrees, both axes) for a MultiPolygon part to be kept.
# Removes tiny islands that are invisible at quiz-game zoom levels.
MIN_PART_BBOX = 0.03


# ── Geometry helpers ──────────────────────────────────────────────────────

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
    No simplification — shared borders remain bit-for-bit identical between
    adjacent states so they fit together without gaps or overlaps.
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


# ── Pretty-printer ────────────────────────────────────────────────────────
#
# Structured indentation for feature metadata (easy to read and diff), but
# each coordinate ring stays on one compact line — no per-point line breaks.
# JSON is parsed once at launch into Swift structs, so formatting has zero
# effect on app runtime performance.

def _ring_str(ring):
    return "[" + ",".join(f"[{c[0]},{c[1]}]" for c in ring) + "]"


def _fmt_geom(geom):
    """Geometry block with compact per-ring coordinate lines."""
    GI = "        "    #  8 sp — geometry body
    RI = "          "  # 10 sp — ring / poly entries
    PI = "            " # 12 sp — rings inside a MultiPolygon poly

    t = geom["type"]
    if t == "Polygon":
        rings = (",\n" + RI).join(_ring_str(r) for r in geom["coordinates"])
        return (f'{{\n{GI}"type": "Polygon",\n'
                f'{GI}"coordinates": [\n{RI}{rings}\n{GI}]\n      }}')

    if t == "MultiPolygon":
        poly_strs = []
        for poly in geom["coordinates"]:
            rings = (",\n" + PI).join(_ring_str(r) for r in poly)
            poly_strs.append(f'[\n{PI}{rings}\n{RI}]')
        polys = (",\n" + RI).join(poly_strs)
        return (f'{{\n{GI}"type": "MultiPolygon",\n'
                f'{GI}"coordinates": [\n{RI}{polys}\n{GI}]\n      }}')

    return json.dumps(geom)


def _fmt_props(props):
    """Properties block with compact number-array values."""
    PI = "        "  # 8 sp — key/value pairs
    CI = "      "    # 6 sp — closing brace

    def _val(v):
        if isinstance(v, list) and all(isinstance(x, (int, float)) for x in v):
            return "[" + ", ".join(str(x) for x in v) + "]"
        return json.dumps(v, ensure_ascii=False)

    items = list(props.items())
    lines = ["{"]
    for i, (k, v) in enumerate(items):
        comma = "," if i < len(items) - 1 else ""
        lines.append(f'{PI}{json.dumps(k)}: {_val(v)}{comma}')
    lines.append(CI + "}")
    return "\n".join(lines)


def write_geojson(coll, path):
    FI = "    "   # 4 sp — feature braces
    KI = "      " # 6 sp — keys inside each feature

    features = coll["features"]
    with open(path, "w", encoding="utf-8") as f:
        f.write('{\n  "type": "FeatureCollection",\n  "features": [\n')
        for i, feat in enumerate(features):
            f.write(f'{FI}{{\n')
            f.write(f'{KI}"type": "Feature",\n')
            f.write(f'{KI}"properties": {_fmt_props(feat["properties"])},\n')
            geom = feat["geometry"]
            if geom is None:
                f.write(f'{KI}"geometry": null\n')
            else:
                f.write(f'{KI}"geometry": {_fmt_geom(geom)}\n')
            f.write(FI + "}")
            f.write(",\n" if i < len(features) - 1 else "\n")
        f.write("  ]\n}\n")


# ── Main ──────────────────────────────────────────────────────────────────

def main():
    print("Downloading Natural Earth admin-1 data (~7 MB)…")
    try:
        with urlopen(NE_URL, timeout=60) as resp:
            ne = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    features = []
    found = set()

    for feat in ne["features"]:
        props = feat.get("properties", {})
        if props.get("adm0_a3") != "USA":
            continue
        name = props.get("name", "")
        if name not in STATES:
            continue

        info = STATES[name]
        sid = info["id"]
        geom = feat.get("geometry")
        if not geom:
            print(f"  ⚠ {name}: no geometry, skipping", file=sys.stderr)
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
                "id": sid,
                "name": name,
                "kind": "country",
                "centroid": [clon, clat],
                "bbox": [round(v, 6) for v in bb],
                "labelAnchor": info["labelAnchor"],
            },
            "geometry": cg,
        })

        cc = info["capCoord"]
        features.append({
            "type": "Feature",
            "properties": {
                "id": f"{sid}-CAP",
                "name": info["capital"],
                "kind": "capital",
                "centroid": cc,
                "bbox": [round(cc[0]-0.05, 4), round(cc[1]-0.05, 4),
                         round(cc[0]+0.05, 4), round(cc[1]+0.05, 4)],
                "subtitle": name,
            },
            "geometry": None,
        })
        found.add(name)
        print(f"  ✓ {name} ({sid})")

    missing = [n for n in STATES if n not in found]
    for n in missing:
        print(f"  ✗ {n} — not found in Natural Earth data", file=sys.stderr)

    if not features:
        sys.exit("No features generated. Check that the Natural Earth property names haven't changed.")

    out = os.path.abspath(OUTPUT)
    write_geojson({"type": "FeatureCollection", "features": features}, out)
    print(f"\nWrote {len(features)} features → {out}")
    print("Rebuild in Xcode to pick up the updated geometry.")


if __name__ == "__main__":
    main()
