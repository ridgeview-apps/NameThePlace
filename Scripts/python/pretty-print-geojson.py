#!/usr/bin/env python3
"""
Pretty-prints existing NameThePlace GeoJSON files using the same format as
us-states-places.geojson: structured indentation for feature metadata, compact
per-ring coordinate lines (one ring per line, not one point per line).

Usage: python3 Scripts/python/pretty-print-geojson.py [file ...]
       (defaults to all *.geojson files in NameThePlace/Resources/)
"""

import json, os, sys
from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
RESOURCES = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources")


def reformat(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    if data.get("type") != "FeatureCollection":
        print(f"  skip {os.path.basename(path)} — not a FeatureCollection")
        return
    write_geojson(data, path)
    print(f"  ✓ {os.path.basename(path)} ({len(data['features'])} features)")


def main():
    targets = sys.argv[1:]
    if not targets:
        targets = sorted(
            os.path.join(RESOURCES, f)
            for f in os.listdir(RESOURCES)
            if f.endswith(".geojson")
        )
    for path in targets:
        reformat(os.path.abspath(path))


if __name__ == "__main__":
    main()
