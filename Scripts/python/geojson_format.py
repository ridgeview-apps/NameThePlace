"""
Shared GeoJSON pretty-printer for NameThatPlace scripts.

Format: structured indentation for feature metadata, compact per-ring
coordinate lines (one ring per line, not one point per line).
"""

import json


def _ring_str(ring):
    return "[" + ",".join(f"[{c[0]},{c[1]}]" for c in ring) + "]"


def _fmt_geom(geom):
    GI = "        "     #  8 sp — geometry body
    RI = "          "   # 10 sp — ring / poly entries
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
    """Write a GeoJSON FeatureCollection to path with structured formatting."""
    FI = "    "   # 4 sp — feature braces
    KI = "      " # 6 sp — keys inside each feature

    features = coll["features"]
    with open(path, "w", encoding="utf-8") as f:
        f.write('{\n  "type": "FeatureCollection",\n  "features": [\n')
        for i, feat in enumerate(features):
            f.write(f'{FI}{{\n')
            f.write(f'{KI}"type": "Feature",\n')
            f.write(f'{KI}"properties": {_fmt_props(feat["properties"])},\n')
            geom = feat.get("geometry")
            if geom is None:
                f.write(f'{KI}"geometry": null\n')
            else:
                f.write(f'{KI}"geometry": {_fmt_geom(geom)}\n')
            f.write(FI + "}")
            f.write(",\n" if i < len(features) - 1 else "\n")
        f.write("  ]\n}\n")
