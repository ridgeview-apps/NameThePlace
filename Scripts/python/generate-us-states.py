#!/usr/bin/env python3
"""
Generates Resources/Subnational/us-states-places.geojson from Natural Earth 10m admin-1 data.

No polygon simplification is applied — shared state borders stay topologically
identical between adjacent states, so polygons fit together without gaps or
overlaps.

Requires: Python 3.6+, internet connection (~7 MB one-time download)
Usage:    python3 Scripts/python/generate-us-states.py
"""

import json, os, sys
from urllib.request import urlopen
from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/us-states-places.geojson")

# Pinned Natural Earth release. Do NOT use a moving ref (e.g. "master"): the
# generated GeoJSON is committed, and verify_data.py regenerates and byte-compares
# against it, so the source must be immutable for the check to be meaningful.
# Bump this tag deliberately, then regenerate and commit the resulting data.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_10m_admin_1_states_provinces.geojson"
)

# State name as it appears in Natural Earth → app metadata.
STATES = {
    # Northeast
    "Maine":              {"id": "ME", "labelAnchor": [-69.0,   45.5],  "capital": "Augusta",        "capCoord": [-69.77,  44.32]},
    "New Hampshire":      {"id": "NH", "labelAnchor": [-71.6,   43.7],  "capital": "Concord",        "capCoord": [-71.54,  43.21]},
    "Vermont":            {"id": "VT", "labelAnchor": [-72.65,  44.0],  "capital": "Montpelier",     "capCoord": [-72.58,  44.26]},
    "Massachusetts":      {"id": "MA", "labelAnchor": [-72.0,   42.4],  "capital": "Boston",         "capCoord": [-71.06,  42.36]},
    "Rhode Island":       {"id": "RI", "labelAnchor": [-71.5,   41.68], "capital": "Providence",     "capCoord": [-71.41,  41.82]},
    "Connecticut":        {"id": "CT", "labelAnchor": [-72.7,   41.6],  "capital": "Hartford",       "capCoord": [-72.68,  41.76]},
    "New York":           {"id": "NY", "labelAnchor": [-76.0,   43.2],  "capital": "Albany",         "capCoord": [-73.75,  42.65]},
    "New Jersey":         {"id": "NJ", "labelAnchor": [-74.4,   40.1],  "capital": "Trenton",        "capCoord": [-74.76,  40.22]},
    "Pennsylvania":       {"id": "PA", "labelAnchor": [-77.2,   40.9],  "capital": "Harrisburg",     "capCoord": [-76.89,  40.27]},
    "Delaware":           {"id": "DE", "labelAnchor": [-75.5,   39.1],  "capital": "Dover",          "capCoord": [-75.52,  39.16]},
    # Mid-Atlantic & South
    "Maryland":           {"id": "MD", "labelAnchor": [-77.0,   39.4],  "capital": "Annapolis",      "capCoord": [-76.49,  38.98]},
    "Virginia":           {"id": "VA", "labelAnchor": [-78.5,   37.5],  "capital": "Richmond",       "capCoord": [-77.46,  37.54]},
    "West Virginia":      {"id": "WV", "labelAnchor": [-80.5,   38.7],  "capital": "Charleston",     "capCoord": [-81.63,  38.35]},
    "North Carolina":     {"id": "NC", "labelAnchor": [-79.5,   35.5],  "capital": "Raleigh",        "capCoord": [-78.64,  35.78]},
    "South Carolina":     {"id": "SC", "labelAnchor": [-80.9,   33.9],  "capital": "Columbia",       "capCoord": [-81.03,  34.00]},
    "Georgia":            {"id": "GA", "labelAnchor": [-83.5,   32.7],  "capital": "Atlanta",        "capCoord": [-84.39,  33.75]},
    "Florida":            {"id": "FL", "labelAnchor": [-82.0,   28.5],  "capital": "Tallahassee",    "capCoord": [-84.28,  30.44]},
    # Midwest
    "Ohio":               {"id": "OH", "labelAnchor": [-82.7,   40.4],  "capital": "Columbus",       "capCoord": [-82.99,  39.96]},
    "Michigan":           {"id": "MI", "labelAnchor": [-84.5,   43.5],  "capital": "Lansing",        "capCoord": [-84.55,  42.73]},
    "Indiana":            {"id": "IN", "labelAnchor": [-86.2,   40.0],  "capital": "Indianapolis",   "capCoord": [-86.16,  39.77]},
    "Illinois":           {"id": "IL", "labelAnchor": [-89.2,   40.0],  "capital": "Springfield",    "capCoord": [-89.65,  39.80]},
    "Wisconsin":          {"id": "WI", "labelAnchor": [-89.8,   44.5],  "capital": "Madison",        "capCoord": [-89.40,  43.07]},
    "Minnesota":          {"id": "MN", "labelAnchor": [-94.5,   46.5],  "capital": "Saint Paul",     "capCoord": [-93.09,  44.94]},
    "Iowa":               {"id": "IA", "labelAnchor": [-93.5,   42.1],  "capital": "Des Moines",     "capCoord": [-93.62,  41.59]},
    "Missouri":           {"id": "MO", "labelAnchor": [-92.5,   38.4],  "capital": "Jefferson City", "capCoord": [-92.17,  38.58]},
    # Great Plains
    "North Dakota":       {"id": "ND", "labelAnchor": [-100.5,  47.5],  "capital": "Bismarck",       "capCoord": [-100.78, 46.81]},
    "South Dakota":       {"id": "SD", "labelAnchor": [-100.3,  44.5],  "capital": "Pierre",         "capCoord": [-100.34, 44.37]},
    "Nebraska":           {"id": "NE", "labelAnchor": [-99.5,   41.5],  "capital": "Lincoln",        "capCoord": [-96.68,  40.81]},
    "Kansas":             {"id": "KS", "labelAnchor": [-98.4,   38.5],  "capital": "Topeka",         "capCoord": [-95.69,  39.05]},
    # South
    "Kentucky":           {"id": "KY", "labelAnchor": [-85.3,   37.5],  "capital": "Frankfort",      "capCoord": [-84.87,  38.20]},
    "Tennessee":          {"id": "TN", "labelAnchor": [-86.5,   35.8],  "capital": "Nashville",      "capCoord": [-86.78,  36.17]},
    "Alabama":            {"id": "AL", "labelAnchor": [-86.8,   32.7],  "capital": "Montgomery",     "capCoord": [-86.30,  32.36]},
    "Mississippi":        {"id": "MS", "labelAnchor": [-89.7,   32.7],  "capital": "Jackson",        "capCoord": [-90.18,  32.30]},
    "Arkansas":           {"id": "AR", "labelAnchor": [-92.4,   34.8],  "capital": "Little Rock",    "capCoord": [-92.29,  34.75]},
    "Louisiana":          {"id": "LA", "labelAnchor": [-92.5,   31.0],  "capital": "Baton Rouge",    "capCoord": [-91.19,  30.45]},
    "Oklahoma":           {"id": "OK", "labelAnchor": [-97.5,   35.5],  "capital": "Oklahoma City",  "capCoord": [-97.52,  35.47]},
    "Texas":              {"id": "TX", "labelAnchor": [-99.5,   31.5],  "capital": "Austin",         "capCoord": [-97.74,  30.27]},
    # Mountain West
    "Montana":            {"id": "MT", "labelAnchor": [-110.0,  47.0],  "capital": "Helena",         "capCoord": [-112.03, 46.60]},
    "Wyoming":            {"id": "WY", "labelAnchor": [-107.5,  43.0],  "capital": "Cheyenne",       "capCoord": [-104.82, 41.14]},
    "Colorado":           {"id": "CO", "labelAnchor": [-105.5,  39.0],  "capital": "Denver",         "capCoord": [-104.99, 39.74]},
    "New Mexico":         {"id": "NM", "labelAnchor": [-106.1,  34.4],  "capital": "Santa Fe",       "capCoord": [-105.96, 35.69]},
    "Arizona":            {"id": "AZ", "labelAnchor": [-111.8,  34.3],  "capital": "Phoenix",        "capCoord": [-112.07, 33.45]},
    "Utah":               {"id": "UT", "labelAnchor": [-111.5,  39.5],  "capital": "Salt Lake City", "capCoord": [-111.89, 40.76]},
    "Nevada":             {"id": "NV", "labelAnchor": [-116.8,  39.5],  "capital": "Carson City",    "capCoord": [-119.77, 39.16], "capLabelDir": "right"},
    "Idaho":              {"id": "ID", "labelAnchor": [-114.5,  44.5],  "capital": "Boise",          "capCoord": [-116.20, 43.62]},
    # Pacific
    "Washington":         {"id": "WA", "labelAnchor": [-120.5,  47.4],  "capital": "Olympia",        "capCoord": [-122.90, 47.04]},
    "Oregon":             {"id": "OR", "labelAnchor": [-120.5,  44.0],  "capital": "Salem",          "capCoord": [-123.03, 44.93]},
    "California":         {"id": "CA", "labelAnchor": [-119.5,  37.5],  "capital": "Sacramento",     "capCoord": [-121.47, 38.58]},
    # Non-continental
    "Alaska":             {"id": "AK", "labelAnchor": [-153.0,  64.0],  "capital": "Juneau",         "capCoord": [-134.42, 58.30]},
    "Hawaii":             {"id": "HI", "labelAnchor": [-156.5,  20.5],  "capital": "Honolulu",       "capCoord": [-157.83, 21.31]},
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
        cap_props = {
            "id": f"{sid}-CAP",
            "name": info["capital"],
            "kind": "capital",
            "centroid": cc,
            "bbox": [round(cc[0]-0.05, 4), round(cc[1]-0.05, 4),
                     round(cc[0]+0.05, 4), round(cc[1]+0.05, 4)],
            "subtitle": name,
        }
        # Optional labelDirection to steer a capital label clear of a neighbour
        # (e.g. NV's Carson City clashing with CA). Defaults to below when absent.
        if info.get("capLabelDir"):
            cap_props["labelDirection"] = info["capLabelDir"]
        features.append({
            "type": "Feature",
            "properties": cap_props,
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
