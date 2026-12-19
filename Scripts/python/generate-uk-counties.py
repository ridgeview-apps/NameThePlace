#!/usr/bin/env python3
"""
Natural Earth ships England as 152 local-authority districts, not ceremonial counties,
so each county is the union of its districts. They come from one consistent layer, so
neighbouring counties share exact border vertices (the topology rule in
docs/decisions.md).

Districts are keyed on `iso_3166_2`, not `name`: Natural Earth mislabels a few (e.g.
GB-WRL "Halton" is really Wirral, GB-SHN "Merseyside" is really St Helens).
"""

import json, os, sys
from urllib.request import urlopen

from shapely.geometry import shape, mapping
from shapely.ops import unary_union

from geojson_format import write_geojson

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUTPUT = os.path.join(SCRIPT_DIR, "../../NameThePlace/Resources/Subnational/english-counties-places.geojson")

# A pinned tag, not a moving ref like "master": verify_data.py byte-compares the
# regenerated output against the committed copy, so the source must not change.
NE_REF = "v5.1.2"
NE_URL = (
    f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector"
    f"/{NE_REF}/geojson/ne_10m_admin_1_states_provinces.geojson"
)

ENGLAND_REGIONS = {
    "East", "East Midlands", "Greater London", "North East", "North West",
    "South East", "South West", "West Midlands", "Yorkshire and the Humber",
}

# Backdrops come from the same admin-1 layer as the counties, so they share exact
# border vertices with England. Scotland is every remaining GBR region, so a new
# Natural Earth region name can't silently drop Scottish territory. Ireland is one
# backdrop from both Northern Ireland (GBR) and the Republic (IRL): unioning them
# removes the internal border, so the detailed Northern Ireland can't mismatch a
# coarser Republic underneath it.
WALES_REGIONS = {"East Wales", "West Wales and the Valleys"}
NI_REGIONS = {"Northern Ireland"}

# Every English district appears in exactly one county (checked in main()).
# Stockton-on-Tees (GB-STT) straddles the Tees between Durham and North Yorkshire,
# but Natural Earth has it as one polygon, so it all goes to Durham, where its
# administrative centre is.
COUNTIES = {
    "BED": {"name": "Bedfordshire",              "iso": ["GB-BDF", "GB-CBF", "GB-LUT"]},
    "BRK": {"name": "Berkshire",                 "iso": ["GB-BRC", "GB-RDG", "GB-SLG", "GB-WBK", "GB-WNM", "GB-WOK"]},
    "BRI": {"name": "Bristol",                   "iso": ["GB-BST"]},
    "BKM": {"name": "Buckinghamshire",           "iso": ["GB-BKM", "GB-MIK"]},
    "CAM": {"name": "Cambridgeshire",            "iso": ["GB-CAM", "GB-PTE"]},
    "CHS": {"name": "Cheshire",                  "iso": ["GB-CHE", "GB-CHW", "GB-HAL", "GB-WRT"]},
    "CON": {"name": "Cornwall",                  "iso": ["GB-CON", "GB-IOS"]},
    "CMA": {"name": "Cumbria",                   "iso": ["GB-CMA"]},
    "DBY": {"name": "Derbyshire",                "iso": ["GB-DBY", "GB-DER"]},
    "DEV": {"name": "Devon",                     "iso": ["GB-DEV", "GB-PLY", "GB-TOB"]},
    "DOR": {"name": "Dorset",                    "iso": ["GB-DOR", "GB-BMH", "GB-POL"]},
    "DUR": {"name": "Durham",                    "iso": ["GB-DUR", "GB-DAL", "GB-HPL", "GB-STT"]},
    "ERY": {"name": "East Riding of Yorkshire",  "iso": ["GB-ERY", "GB-KHL"]},
    "ESX": {"name": "East Sussex",               "iso": ["GB-ESX", "GB-BNH"]},
    "ESS": {"name": "Essex",                     "iso": ["GB-ESS", "GB-SOS", "GB-THR"]},
    "GLS": {"name": "Gloucestershire",           "iso": ["GB-GLS", "GB-SGC"]},
    "LDN": {"name": "Greater London",            "iso": [
        "GB-BDG", "GB-BNE", "GB-BEN", "GB-BEX", "GB-BRY", "GB-CMD", "GB-CRY", "GB-EAL",
        "GB-ENF", "GB-GRE", "GB-HCK", "GB-HMF", "GB-HRY", "GB-HRW", "GB-HAV", "GB-HIL",
        "GB-HNS", "GB-ISL", "GB-KEC", "GB-KTT", "GB-LBH", "GB-LEW", "GB-MRT", "GB-NWM",
        "GB-RDB", "GB-RIC", "GB-SWK", "GB-STN", "GB-TWH", "GB-WFT", "GB-WND", "GB-WSM",
    ]},
    "GTM": {"name": "Greater Manchester",        "iso": [
        "GB-MAN", "GB-BOL", "GB-BUR", "GB-OLD", "GB-RCH", "GB-SLF", "GB-SKP", "GB-TAM",
        "GB-TRF", "GB-WGN",
    ]},
    "HAM": {"name": "Hampshire",                 "iso": ["GB-HAM", "GB-POR", "GB-STH"]},
    "HEF": {"name": "Herefordshire",             "iso": ["GB-HEF"]},
    "HRT": {"name": "Hertfordshire",             "iso": ["GB-HRT"]},
    "IOW": {"name": "Isle of Wight",             "iso": ["GB-IOW"]},
    "KEN": {"name": "Kent",                      "iso": ["GB-KEN", "GB-MDW"]},
    "LAN": {"name": "Lancashire",                "iso": ["GB-LAN", "GB-BBD", "GB-BPL"]},
    "LEI": {"name": "Leicestershire",            "iso": ["GB-LEC", "GB-LCE"]},
    "LIN": {"name": "Lincolnshire",              "iso": ["GB-LIN", "GB-NLN", "GB-NEL"]},
    "LOC": {"name": "City of London",            "iso": ["GB-LND"]},
    "MSY": {"name": "Merseyside",                "iso": ["GB-LIV", "GB-KWL", "GB-SFT", "GB-SHN", "GB-WRL"]},
    "NFK": {"name": "Norfolk",                   "iso": ["GB-NFK"]},
    "NTH": {"name": "Northamptonshire",          "iso": ["GB-NTH"]},
    "NBL": {"name": "Northumberland",            "iso": ["GB-NBL"]},
    "NYK": {"name": "North Yorkshire",           "iso": ["GB-NYK", "GB-MDB", "GB-RCC", "GB-YOR"]},
    "NTT": {"name": "Nottinghamshire",           "iso": ["GB-NTT", "GB-NGM"]},
    "OXF": {"name": "Oxfordshire",               "iso": ["GB-OXF"]},
    "RUT": {"name": "Rutland",                   "iso": ["GB-RUT"]},
    "SHR": {"name": "Shropshire",                "iso": ["GB-SHR", "GB-TFW"]},
    "SOM": {"name": "Somerset",                  "iso": ["GB-SOM", "GB-BAS", "GB-NSM"]},
    "SYK": {"name": "South Yorkshire",           "iso": ["GB-SHF", "GB-BNS", "GB-DNC", "GB-ROT"]},
    "STS": {"name": "Staffordshire",             "iso": ["GB-STS", "GB-STE"]},
    "SFK": {"name": "Suffolk",                   "iso": ["GB-SFK"]},
    "SRY": {"name": "Surrey",                    "iso": ["GB-SRY"]},
    "TWR": {"name": "Tyne and Wear",             "iso": ["GB-NET", "GB-GAT", "GB-NTY", "GB-STY", "GB-SND"]},
    "WAR": {"name": "Warwickshire",              "iso": ["GB-WAR"]},
    "WMD": {"name": "West Midlands",             "iso": ["GB-BIR", "GB-COV", "GB-DUD", "GB-SAW", "GB-SOL", "GB-WLL", "GB-WLV"]},
    "WSX": {"name": "West Sussex",               "iso": ["GB-WSX"]},
    "WYK": {"name": "West Yorkshire",            "iso": ["GB-LDS", "GB-BRD", "GB-CLD", "GB-KIR", "GB-WKF"]},
    "WIL": {"name": "Wiltshire",                 "iso": ["GB-WIL", "GB-SWD"]},
    "WOR": {"name": "Worcestershire",            "iso": ["GB-WOR"]},
}

LABEL_ANCHORS = {
    "BED": [-0.46, 52.13],
    "BRK": [-1.20, 51.44],
    "BRI": [-2.59, 51.46],
    "BKM": [-0.86, 51.83],
    "CAM": [0.10, 52.35],
    "CHS": [-2.55, 53.18],
    "CON": [-4.75, 50.45],
    "CMA": [-2.90, 54.55],
    "DBY": [-1.60, 53.10],
    "DEV": [-3.75, 50.75],
    "DOR": [-2.30, 50.80],
    "DUR": [-1.75, 54.72],
    "ERY": [-0.55, 53.90],
    "ESX": [0.30, 50.92],
    "ESS": [0.55, 51.80],
    "GLS": [-2.15, 51.83],
    "LDN": [-0.12, 51.50],
    "GTM": [-2.30, 53.55],
    "HAM": [-1.25, 51.05],
    "HEF": [-2.75, 52.10],
    "HRT": [-0.25, 51.85],
    "IOW": [-1.30, 50.67],
    "KEN": [0.75, 51.20],
    "LAN": [-2.65, 53.85],
    "LEI": [-1.05, 52.68],
    "LIN": [-0.30, 53.10],
    "LOC": [-0.09, 51.515],
    "MSY": [-2.95, 53.45],
    "NFK": [1.00, 52.65],
    "NTH": [-0.85, 52.30],
    "NBL": [-2.05, 55.30],
    "NYK": [-1.35, 54.15],
    "NTT": [-1.00, 53.10],
    "OXF": [-1.25, 51.78],
    "RUT": [-0.65, 52.66],
    "SHR": [-2.75, 52.65],
    "SOM": [-3.05, 51.10],
    "SYK": [-1.35, 53.48],
    "STS": [-2.05, 52.85],
    "SFK": [1.05, 52.20],
    "SRY": [-0.45, 51.25],
    "TWR": [-1.55, 54.95],
    "WAR": [-1.55, 52.30],
    "WMD": [-1.90, 52.50],
    "WSX": [-0.50, 50.95],
    "WYK": [-1.70, 53.72],
    "WIL": [-1.90, 51.35],
    "WOR": [-2.20, 52.25],
}

# In degrees, on both axes. The Isle of Wight and the Isles of Scilly must clear it.
MIN_PART_BBOX = 0.015


# -- Geometry helpers ---------------------------------------------------------

def _ring_2d(ring):
    return [[round(c[0], 6), round(c[1], 6)] for c in ring]


def _is_meaningful(poly_coords):
    ext = poly_coords[0]
    lons = [c[0] for c in ext]
    lats = [c[1] for c in ext]
    return (max(lons) - min(lons)) >= MIN_PART_BBOX and (max(lats) - min(lats)) >= MIN_PART_BBOX


def clean_geom(geom):
    """Drops tiny MultiPolygon parts; see MIN_PART_BBOX."""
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

    by_iso = {}
    english_isos = set()
    backdrop_geoms = {"GB-SCT": [], "GB-WLS": [], "IE-ISL": []}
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
        if region in ENGLAND_REGIONS:
            code = props.get("iso_3166_2")
            if not code:
                continue
            english_isos.add(code)
            by_iso[code] = shape(geom)
        elif region in WALES_REGIONS:
            backdrop_geoms["GB-WLS"].append(shape(geom))
        elif region in NI_REGIONS:
            backdrop_geoms["IE-ISL"].append(shape(geom))
        else:
            backdrop_geoms["GB-SCT"].append(shape(geom))

    mapped = set(seen)
    missing_from_map = sorted(english_isos - mapped)
    unknown_in_map = sorted(mapped - english_isos)
    if missing_from_map:
        print(f"  ✗ English districts not assigned to any county: {missing_from_map}", file=sys.stderr)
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
        print(f"  + {info['name']} ({cid}) — {len(info['iso'])} district(s)")

    backdrop_names = {"GB-SCT": "Scotland", "GB-WLS": "Wales", "IE-ISL": "Ireland"}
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
    print(f"\nWrote {len(COUNTIES)} ceremonial counties + {len(backdrop_names)} backdrops to {OUTPUT}")


if __name__ == "__main__":
    main()
