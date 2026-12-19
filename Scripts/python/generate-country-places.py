#!/usr/bin/env python3
"""
Usage, from the repo root:
    uv run --project Scripts/python python Scripts/python/generate-country-places.py <region>

Regions: europe, north-america, asia, africa, south-america, oceania

Uses 50m data by default, not 10m: 10m's vertex count causes jitter during pan and
zoom. A region can set "resolution": "10m" if it needs the detail. See the topology
rule in docs/decisions.md before simplifying anything.
"""

import json, os, sys
from urllib.request import urlopen
from geojson_format import write_geojson

try:
    from shapely.geometry import shape, box, mapping, MultiPolygon
    from shapely.ops import unary_union
    HAS_SHAPELY = True
except ImportError:
    HAS_SHAPELY = False

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))

# A pinned tag, not a moving ref like "master": verify_data.py byte-compares the
# regenerated output against the committed copy, so the source must not change.
NE_REF = "v5.1.2"
_NE_BASE = f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector/{NE_REF}/geojson"

NE_COUNTRIES_URLS = {
    "50m": f"{_NE_BASE}/ne_50m_admin_0_countries.geojson",
    "10m": f"{_NE_BASE}/ne_10m_admin_0_countries.geojson",
}
# Same schema as countries, but overseas territories are separate features rather
# than parts of the sovereign country's MultiPolygon.
NE_MAP_UNITS_URLS = {
    "50m": f"{_NE_BASE}/ne_50m_admin_0_map_units.geojson",
    "10m": f"{_NE_BASE}/ne_10m_admin_0_map_units.geojson",
}
NE_PLACES_URL = f"{_NE_BASE}/ne_10m_populated_places.geojson"

# ── Region configuration ──────────────────────────────────────────────────────
#
# adm0_ids:         Natural Earth ADM0_A3 codes. Use these, not ISO_A3 — France
#                   and Norway have ISO_A3 = -99 in Natural Earth data.
# resolution:       "50m" (default) or "10m".
# include_capitals: emit a capital entry (kind: capital) for each country.
# skip_cap_ids:     countries whose capital entry should be omitted; typically
#                   self-referential city-states (Vatican).
# cap_label_dir:    labelDirection overrides for specific capital entries (keyed
#                   by country ADM0_A3). Defaults to "below" when absent.
# cap_name_overrides: English name replacements for capitals that Natural Earth
#                   stores in local language (keyed by country ADM0_A3).
# clip_regions:     list of [minLon, minLat, maxLon, maxLat]. A MultiPolygon
#                   part is kept if its centroid falls inside ANY of these
#                   regions. Use multiple regions to retain geographically
#                   separated parts of a country (e.g. Iceland vs mainland EU)
#                   while still excluding distant overseas territories.
# exclude_regions:  list of [minLon, minLat, maxLon, maxLat]. A part whose
#                   centroid falls in ANY of these is always dropped, even if
#                   it passed clip_regions. Use for remote territories that
#                   slip through the clip (e.g. Jan Mayen for Norway).
# merge_map_units:  dict of country ADM0_A3 -> list of Natural Earth map-unit
#                   ADM0_A3 IDs to union into that country before writing. Use
#                   for disputed/de facto units that should render as part of
#                   the quiz country rather than appear as missing land.

REGIONS = {
    "europe": {
        "output": "../../NameThePlace/Resources/World/europe-places.geojson",
        "adm0_ids": [
            "ISL", "IRL", "GBR",
            "PRT", "ESP", "AND",
            "FRA", "MCO", "LUX", "BEL", "NLD",
            "DEU", "LIE", "CHE", "AUT",
            "ITA", "SMR", "VAT",
            "MLT", "GRC", "CYP",
            "ALB", "MNE", "KOS", "MKD", "BGR", "SRB", "BIH", "HRV", "SVN",
            "HUN", "ROU", "MDA", "UKR", "BLR", "RUS",
            "POL", "LTU", "LVA", "EST",
            "FIN", "SWE", "NOR", "DNK",
            "CZE", "SVK",
        ],
        # Keyed by ADM0_A3: the [minLon, minLat, maxLon, maxLat] box to keep, via Shapely.
        # A country whose main landmass centroid falls outside clip_regions also needs
        # no_clip_ids, or the centroid filter drops it first.
        "no_clip_ids": {"RUS"},  # bypass centroid filter so all parts reach Shapely
        "clip_geometry": {
            # 100°E is well east of European Russia's cameraOverride (20–65°E), so the
            # straight cut stays off-screen. Drops the Far East, which crosses the antimeridian.
            "RUS": [19.0, 44.0, 100.0, 77.0],
        },
        "include_capitals": True,
        "skip_cap_ids": {"VAT"},
        "cap_label_dir": {
            "SVK": "right",   # Bratislava: avoids overlap with Vienna
            "AUT": "left",    # Vienna: avoids overlap with Bratislava
        },
        "cap_name_overrides": {
            "DNK": "Copenhagen",        # Natural Earth uses 'København'
            "AND": "Andorra la Vella",  # Natural Earth uses 'Andorra'
            "LUX": "Luxembourg City",   # disambiguates from the country name
            "UKR": "Kyiv",              # Natural Earth may use 'Kiev'
            "KOS": "Pristina",           # Natural Earth may use 'Prishtina'
            "CYP": "Nicosia",
            "GRC": "Athens",            # Natural Earth may use 'Athina'
        },
        "clip_regions": [
            [-11.0, 34.0, 52.0, 72.0],  # mainland Europe incl. Cyprus & Ukraine
            [-26.0, 62.0, -12.0, 68.0], # Iceland
        ],
        "exclude_regions": [
            [-11.0, 70.0, -7.0, 73.0],  # Jan Mayen (Norwegian territory, too remote)
        ],
    },
    "north-america": {
        "output": "../../NameThePlace/Resources/World/north-america-places.geojson",
        "adm0_ids": [
            "CAN", "USA", "MEX",
            "GTM", "BLZ", "HND", "SLV", "NIC", "CRI", "PAN",
            "CUB", "JAM", "HTI", "DOM", "BHS",
            "ATG", "KNA", "DMA", "LCA", "BRB", "VCT", "GRD", "TTO",
        ],
        "include_capitals": True,
        "cap_name_overrides": {
            "MEX": "Mexico City",
        },
        "cap_label_dir": {
            "HND": "above",  # Tegucigalpa: lift label clear of the Central America crowd
        },
        # NE's LABEL_X/Y for these multi-island states sits in the sea between islands.
        "label_anchor_overrides": {
            "ATG": [-61.7857, 17.084],
            "VCT": [-61.2011, 13.2486],
            "TTO": [-61.2525, 10.4343],
        },
        # Canada: 75°N falls in the open water of the Parry Channel, so the cut doesn't
        #   slice an island. simplify_islands then thins the ocean-only islands.
        # USA: drops Hawaii and the far Aleutians, which cross the antimeridian and widen
        #   the bbox to nearly the whole world.
        "clip_geometry": {
            "CAN": [-141.0, 41.0, -52.0, 75.0],
            "USA": [
                [-126.0, 24.0, -65.0, 50.0],   # contiguous lower-48
                [-168.0, 54.0, -130.0, 72.0],   # Alaska mainland + panhandle
            ],
        },
        # Douglas-Peucker tolerance in degrees; see simplify_non_mainland.
        "simplify_islands": {"CAN": 0.03},
        "clip_regions": [
            [-180.0, 7.0, -50.0, 84.0],
        ],
    },
    "asia": {
        "output": "../../NameThePlace/Resources/World/asia-places.geojson",
        "adm0_ids": [
            "TUR", "GEO", "ARM", "AZE",
            "SYR", "LBN", "ISR", "PSX", "JOR", "IRQ", "IRN",
            "SAU", "YEM", "OMN", "ARE", "QAT", "BHR", "KWT",
            "KAZ", "UZB", "TKM", "KGZ", "TJK",
            "AFG", "PAK", "IND", "NPL", "BTN", "BGD", "LKA", "MDV",
            "CHN", "MNG", "PRK", "KOR", "JPN", "TWN",
            "MMR", "THA", "LAO", "VNM", "KHM", "MYS", "SGP", "BRN", "IDN", "PHL", "TLS",
        ],
        "id_overrides": {"PSX": "PSE"},  # remap NE code to ISO 3166-1 alpha-3
        "include_capitals": True,
        "cap_name_overrides": {
            "CHN": "Beijing",
        },
        "cap_label_dir": {
            "PSX": "above",  # Ramallah: avoids crowding Jerusalem on the next question
        },
        "label_anchor_overrides": {
            "PSE": [35.2478, 31.948],  # centre on Ramallah; NE label sits further N in the West Bank
            "MYS": [101.6869, 3.139],  # Kuala Lumpur; separates Malaysia from Singapore
            "IDN": [106.8275, -6.1725], # Jakarta; separates Indonesia from Singapore/Malaysia pins
        },
        "clip_regions": [
            [24.0, -12.0, 148.0, 56.0],
        ],
    },
    "africa": {
        "output": "../../NameThePlace/Resources/World/africa-places.geojson",
        "adm0_ids": [
            "MAR", "DZA", "TUN", "LBY", "EGY",
            "MRT", "SEN", "GMB", "GNB", "GIN", "SLE", "LBR",
            "CIV", "GHA", "BFA", "TGO", "BEN", "NGA", "MLI", "NER",
            "CMR", "TCD", "CAF", "COD", "COG", "GAB", "GNQ", "STP", "AGO",
            "SDN", "SDS", "ERI", "ETH", "DJI", "SOM",
            "UGA", "RWA", "BDI", "KEN", "TZA",
            "MOZ", "MWI", "ZMB", "ZWE", "NAM", "BWA", "ZAF", "LSO", "SWZ",
            "CPV", "MDG", "COM", "SYC", "MUS",
        ],
        "include_capitals": True,
        "id_overrides": {"SDS": "SSD"},  # remap NE code to ISO 3166-1 alpha-3
        "cap_name_overrides": {
            "DZA": "Algiers",   # NE may use "Alger"
            "ZAF": "Pretoria",  # use administrative capital; NE may say "Tshwane"
        },
        "label_anchor_overrides": {
            "GNQ": [10.4705, 1.5652],  # mainland Río Muni; NE label sits offshore near Bioko
            "STP": [6.6066, 0.2381],   # São Tomé island; NE label sits in the sea
        },
        # Natural Earth's countries layer leaves Somaliland out of Somalia, so a patch of
        # land would be missing. The course counts it as part of Somalia.
        "merge_map_units": {
            "SOM": ["SOL"],
        },
        # Natural Earth splits Western Sahara along the Moroccan Wall: MAR includes the
        # Moroccan-controlled west, and SAH is only the Polisario "Free Zone". Union them
        # and split at the treaty boundary (27°40'N) to get the whole territory.
        "split_territories": [
            {
                "output_id": "ESH",
                "name": "Western Sahara",
                "iso2": "EH",
                "parent_id": "MAR",       # NE feature carved from; keeps the north side
                "merge_ids": ["SAH"],     # extra NE features unioned in before the split
                "split_lat": 27.6667,     # parallel 27°40'N (Morocco–W. Sahara boundary)
                "keep": "south",          # ESH takes the southern side of the split
                "label_anchor": [-12.63, 23.97],
                "capital": {"name": "El Aaiún", "lon": -13.2033, "lat": 27.1536},
            }
        ],
        "clip_regions": [
            [-26.0, -35.5, 60.0, 38.0],  # covers all of Africa + offshore islands
        ],
    },
    "south-america": {
        "output": "../../NameThePlace/Resources/World/south-america-places.geojson",
        "adm0_ids": [
            "ARG", "BOL", "BRA", "CHL", "COL", "ECU",
            "FRA", "GUY", "PER", "PRY", "SUR", "URY", "VEN",
        ],
        # French Guiana is part of FRA's MultiPolygon in Natural Earth; the clip region
        # keeps only that part, and these overrides rename and re-ID it.
        "name_overrides": {"FRA": "French Guiana"},
        "id_overrides":   {"FRA": "GUF"},
        "iso2_overrides": {"FRA": "GF"},
        "include_capitals": True,
        # Natural Earth gives the FRA feature Paris as its capital.
        "cap_overrides": {"FRA": {"name": "Cayenne", "lon": -52.3333, "lat": 4.9333}},
        # Natural Earth's Paraguay LABEL_X/Y sits high in the Chaco; this is the clipped
        # polygon's centroid.
        "label_anchor_overrides": {"PRY": [-58.4001, -23.2282]},
        "clip_regions": [
            [-82.0, -56.0, -34.0, 13.0],  # South American mainland
        ],
    },
    "oceania": {
        "output": "../../NameThePlace/Resources/World/oceania-places.geojson",
        "adm0_ids": [
            "AUS", "NZL", "PNG", "SLB", "VUT", "FJI",
            "TON", "WSM", "TUV", "KIR",
            "NRU", "MHL", "FSM", "PLW",
        ],
        "include_capitals": True,
        "cap_name_overrides": {
            "NZL": "Wellington",
        },
        # Pacific capitals sit close to their country labels, where the default below
        # placement can collide.
        "cap_label_dir": {
            "FJI": "above",
            "TON": "above",
            "WSM": "above",
            "TUV": "above",
            "KIR": "above",
            "NRU": "above",
            "MHL": "above",
            "FSM": "above",
            "PLW": "above",
        },
        "label_anchor_overrides": {
            "NZL": [176.6102, -38.0081],
            "TUV": [179.2067, -8.5004],
            "KIR": [173.1043, 1.3611],
            "NRU": [166.934, -0.5228],
            "MHL": [171.6536, 7.0132],
            "FSM": [158.185, 6.8875],
            "PLW": [134.6242, 7.5006],
        },
        "clip_geometry": {
            # Natural Earth's NZL includes remote islands near 172°W, which widen the bbox to
            # nearly the whole world and frame the course camera far too high.
            "NZL": [165.0, -48.0, 180.0, -33.0],
        },
        "clip_regions": [
            [110.0, -50.0, 180.0, 10.0],
            [-180.0, -30.0, -130.0, 10.0],
        ],
    },
}

# ISO 3166-1 alpha-2 overrides for countries where Natural Earth ISO_A2 = -99.
# Same data issue as ISO_A3 = -99. Keyed by ADM0_A3.
ISO2_OVERRIDES = {
    "FRA": "FR",
    "NOR": "NO",
    "KOS": "XK",  # Kosovo uses XK informally; Natural Earth ISO_A2 = -99
    "TWN": "TW",  # Taiwan: NE ISO_A2 = "CN-TW"; standard ISO code is TW
}

# Manual fallbacks — used when Natural Earth populated-places lacks a capital
# entry for a given country. Keyed by ADM0_A3.
MANUAL_CAPITALS = {
    # USA: NE may classify Washington D.C. differently; pin it explicitly.
    "USA": {"name": "Washington D.C.", "lon": -77.0369, "lat": 38.8951},
    "SGP": {"name": "Singapore",           "lon": 103.8198, "lat":  1.3521},
    "MDV": {"name": "Malé",                "lon":  73.5093, "lat":  4.1755},
    "BRN": {"name": "Bandar Seri Begawan", "lon": 114.9480, "lat":  4.9431},
    "TLS": {"name": "Dili",                "lon": 125.5736, "lat": -8.5569},
    "BTN": {"name": "Thimphu",             "lon":  89.6386, "lat": 27.4728},
    "ISR": {"name": "Jerusalem",           "lon":  35.2160, "lat": 31.7683},
    "TWN": {"name": "Taipei",              "lon": 121.5654, "lat": 25.0330},
    # Palestine: NE ADM0_A3 is "PSX"; de facto admin capital is Ramallah.
    "PSX": {"name": "Ramallah",            "lon":  35.2004, "lat": 31.9044},
    # Myanmar moved capital from Yangon to Naypyidaw in 2006; NE may lag.
    "MMR": {"name": "Naypyidaw",           "lon":  96.1297, "lat": 19.7633},
    # Kazakhstan renamed Nur-Sultan back to Astana in 2022; NE may use old name.
    "KAZ": {"name": "Astana",              "lon":  71.4460, "lat": 51.1801},
    # Small Caribbean sovereign states are often absent or misclassified in NE.
    "BRB": {"name": "Bridgetown",      "lon": -59.6167, "lat": 13.0975},
    "LCA": {"name": "Castries",        "lon": -60.9875, "lat": 14.0101},
    "VCT": {"name": "Kingstown",       "lon": -61.2248, "lat": 13.1600},
    "GRD": {"name": "Saint George's",  "lon": -61.7488, "lat": 12.0561},
    "ATG": {"name": "Saint John's",    "lon": -61.8456, "lat": 17.1175},
    "DMA": {"name": "Roseau",          "lon": -61.3881, "lat": 15.3017},
    "KNA": {"name": "Basseterre",      "lon": -62.7196, "lat": 17.2968},
    # African island nations often absent from NE populated-places as Admin-0 capital.
    "CPV": {"name": "Praia",       "lon": -23.5133, "lat":  14.9315},
    "STP": {"name": "São Tomé",    "lon":   6.7273, "lat":   0.3365},
    "COM": {"name": "Moroni",      "lon":  43.2551, "lat": -11.7022},
    "SYC": {"name": "Victoria",    "lon":  55.4513, "lat":  -4.6191},
    "MUS": {"name": "Port Louis",  "lon":  57.4989, "lat": -20.1654},
    # Burundi moved its capital from Bujumbura to Gitega in 2019; NE may lag.
    "BDI": {"name": "Gitega",      "lon":  29.9247, "lat":  -3.4271},
    # Equatorial Guinea capital on Bioko island may be absent or misclassified.
    "GNQ": {"name": "Malabo",      "lon":   8.7832, "lat":   3.7504},
    # South Sudan: NE ADM0_A3 is "SDS" (ISO is "SSD"); keyed by ADM0_A3 here.
    "SDS": {"name": "Juba",        "lon":  31.5825, "lat":   4.8517},
    # Tanzania: NE populated-places uses Dar es Salaam; Dodoma is the official capital.
    "TZA": {"name": "Dodoma",      "lon":  35.7396, "lat":  -6.1722},
    # Benin: NE uses Cotonou (de facto); Porto-Novo is the constitutional capital.
    "BEN": {"name": "Porto-Novo",  "lon":   2.6289, "lat":   6.3654},
    # Oceania island nations are often absent or inconsistently classified in NE.
    "FJI": {"name": "Suva",          "lon":  178.4501, "lat": -18.1416},
    "SLB": {"name": "Honiara",       "lon":  159.9729, "lat":  -9.4456},
    "VUT": {"name": "Port Vila",     "lon":  168.3273, "lat": -17.7333},
    "TON": {"name": "Nukuʻalofa",    "lon": -175.2049, "lat": -21.1394},
    "WSM": {"name": "Apia",          "lon": -171.7514, "lat": -13.8333},
    "TUV": {"name": "Funafuti",      "lon":  179.2067, "lat":  -8.5004},
    "KIR": {"name": "South Tarawa",  "lon":  173.0916, "lat":   1.3630},
    "NRU": {"name": "Yaren",         "lon":  166.9211, "lat":  -0.5477},
    "MHL": {"name": "Majuro",        "lon":  171.3803, "lat":   7.1164},
    "FSM": {"name": "Palikir",       "lon":  158.1850, "lat":   6.9178},
    "PLW": {"name": "Ngerulmud",     "lon":  134.6242, "lat":   7.5006},
}


# ── Geometry helpers ──────────────────────────────────────────────────────────

def _ring_2d(ring):
    return [[round(c[0], 6), round(c[1], 6)] for c in ring]


def _keep_part(poly_coords, clip_regions, exclude_regions):
    ext = poly_coords[0]
    lons = [c[0] for c in ext]
    lats = [c[1] for c in ext]
    cx = (min(lons) + max(lons)) / 2
    cy = (min(lats) + max(lats)) / 2
    in_clip = any(r[0] <= cx <= r[2] and r[1] <= cy <= r[3] for r in clip_regions)
    if not in_clip:
        return False
    if exclude_regions and any(r[0] <= cx <= r[2] and r[1] <= cy <= r[3] for r in exclude_regions):
        return False
    return True


def clean_geom(geom, clip_regions, exclude_regions):
    """Strip 3-D coords; remove MultiPolygon parts outside clip_regions or inside exclude_regions."""
    t = geom["type"]
    if t == "Polygon":
        return {"type": "Polygon", "coordinates": [_ring_2d(r) for r in geom["coordinates"]]}
    if t == "MultiPolygon":
        kept = [
            [_ring_2d(r) for r in poly]
            for poly in geom["coordinates"]
            if _keep_part(poly, clip_regions, exclude_regions)
        ]
        if not kept:
            kept = [[_ring_2d(r) for r in geom["coordinates"][0]]]
        if len(kept) == 1:
            return {"type": "Polygon", "coordinates": kept[0]}
        return {"type": "MultiPolygon", "coordinates": kept}
    return geom


def _normalize_shape(result):
    """Collapses GeometryCollections to their polygons; raises RuntimeError if none remain."""
    if result.is_empty:
        raise RuntimeError("geometry operation produced an empty result")
    if result.geom_type == "GeometryCollection":
        polys = [g for g in result.geoms if g.geom_type in ("Polygon", "MultiPolygon")]
        if not polys:
            raise RuntimeError("geometry operation result contains no polygon parts")
        result = unary_union(polys)
    raw = mapping(result)
    if raw["type"] == "Polygon":
        return {
            "type": "Polygon",
            "coordinates": [
                [[round(c[0], 6), round(c[1], 6)] for c in ring]
                for ring in raw["coordinates"]
            ],
        }
    return {
        "type": "MultiPolygon",
        "coordinates": [
            [[[round(c[0], 6), round(c[1], 6)] for c in ring] for ring in poly]
            for poly in raw["coordinates"]
        ],
    }


def shapely_clip(geom_dict, clip_bbox):
    """clip_bbox is one [minLon, minLat, maxLon, maxLat] box or a list of them, unioned.

    Raises RuntimeError if Shapely is missing or the result is empty.
    """
    if not HAS_SHAPELY:
        raise RuntimeError("Shapely required for clip_geometry. Install with: pip install shapely")
    if isinstance(clip_bbox[0], (int, float)):
        clip_bbox = [clip_bbox]
    clip = unary_union([box(b[0], b[1], b[2], b[3]) for b in clip_bbox])
    result = shape(geom_dict).intersection(clip)
    return _normalize_shape(result)


def simplify_non_mainland(geom_dict, tol):
    """The largest part carries any land borders and stays verbatim, so only ocean-only
    islands are thinned (the topology rule in docs/decisions.md)."""
    if not HAS_SHAPELY:
        raise RuntimeError("Shapely required for simplify_islands. Install with: pip install shapely")
    g = shape(geom_dict)
    if g.geom_type == "Polygon":
        return geom_dict
    parts = list(g.geoms)
    mainland = max(parts, key=lambda p: p.area)
    kept = []
    for part in parts:
        if part is mainland:
            kept.append(part)
            continue
        simplified = part.simplify(tol, preserve_topology=True)
        if not simplified.is_empty:
            kept.append(simplified)
    return _normalize_shape(MultiPolygon(kept) if len(kept) > 1 else kept[0])


def split_at_latitude(geom_dicts, split_lat):
    """Returns (north, south)."""
    if not HAS_SHAPELY:
        raise RuntimeError("Shapely required for split_territories. Install with: pip install shapely")
    merged = unary_union([shape(g) for g in geom_dicts])
    north = merged.intersection(box(-180.0, split_lat, 180.0, 90.0))
    south = merged.intersection(box(-180.0, -90.0, 180.0, split_lat))
    return _normalize_shape(north), _normalize_shape(south)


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
    min_lon, max_lon = minimal_longitude_interval(lons)
    return [min_lon, min(lats), max_lon, max(lats)]


def minimal_longitude_interval(lons):
    """Return the shortest longitude interval, using min > max when it wraps."""
    if not lons:
        return [0.0, 0.0]
    normalized = sorted({_normalize_longitude_360(lon) for lon in lons})
    if len(normalized) == 1:
        lon = _normalize_longitude(normalized[0])
        return [lon, lon]

    gaps = []
    for index, lon in enumerate(normalized):
        next_lon = normalized[(index + 1) % len(normalized)]
        if index == len(normalized) - 1:
            next_lon += 360.0
        gaps.append((next_lon - lon, index))

    largest_gap, gap_index = max(gaps)
    if largest_gap <= 0:
        return [-180.0, 180.0]

    start = normalized[(gap_index + 1) % len(normalized)]
    end = normalized[gap_index]
    if start <= end:
        return [round(_normalize_longitude(start), 6), round(_normalize_longitude(end), 6)]
    return [round(_normalize_longitude(start), 6), round(_normalize_longitude(end), 6)]


def _normalize_longitude_360(lon):
    wrapped = lon % 360.0
    return wrapped if wrapped >= 0 else wrapped + 360.0


def _normalize_longitude(lon):
    normalized = ((lon + 180.0) % 360.0) - 180.0
    return 180.0 if normalized == -180.0 and lon > 0 else normalized


def longitude_span(bbox):
    min_lon, _, max_lon, _ = bbox
    span = max_lon - min_lon
    return span if span >= 0 else span + 360.0


def capital_bbox(capital, parent_bbox):
    default_bbox = [
        round(capital["lon"] - 3.0, 4),
        round(capital["lat"] - 3.0, 4),
        round(capital["lon"] + 3.0, 4),
        round(capital["lat"] + 3.0, 4),
    ]
    default_span = max(longitude_span(default_bbox), default_bbox[3] - default_bbox[1])
    parent_span = max(longitude_span(parent_bbox), parent_bbox[3] - parent_bbox[1])
    if parent_span < default_span:
        return [round(v, 6) for v in parent_bbox]
    return default_bbox


def _get(props, *keys, default=None):
    """Try multiple property name variants (Natural Earth uses inconsistent casing)."""
    for k in keys:
        v = props.get(k)
        if v is not None and v != "" and v != "-99" and v != -99:
            return v
    return default


# ── Main ──────────────────────────────────────────────────────────────────────

def main():
    if len(sys.argv) != 2 or sys.argv[1] not in REGIONS:
        sys.exit(f"Usage: {sys.argv[0]} <{'|'.join(REGIONS)}>")

    region = REGIONS[sys.argv[1]]
    clip_regions = region["clip_regions"]
    exclude_regions = region.get("exclude_regions", [])
    no_clip_ids = region.get("no_clip_ids", set())
    clip_geometry = region.get("clip_geometry", {})
    simplify_islands = region.get("simplify_islands", {})
    name_overrides = region.get("name_overrides", {})
    id_overrides = region.get("id_overrides", {})
    iso2_overrides = region.get("iso2_overrides", {})
    target_ids = set(region["adm0_ids"])
    skip_caps = region.get("skip_cap_ids", set())
    cap_label_dir = region.get("cap_label_dir", {})
    cap_name_overrides = region.get("cap_name_overrides", {})
    label_anchor_overrides = region.get("label_anchor_overrides", {})
    merge_map_units = region.get("merge_map_units", {})
    resolution = region.get("resolution", "50m")

    # merge_ids features aren't emitted on their own, but are fetched to union into the
    # parent before the split.
    split_territories = region.get("split_territories", [])
    split_by_parent = {st["parent_id"]: st for st in split_territories}
    split_extra_ids = {mid for st in split_territories for mid in st.get("merge_ids", [])}

    # ── Download countries ────────────────────────────────────────────────────
    url = NE_COUNTRIES_URLS[resolution]
    size = "~4 MB" if resolution == "50m" else "~15 MB"
    print(f"Downloading Natural Earth {resolution} admin-0 countries ({size})…")
    try:
        with urlopen(url, timeout=60) as resp:
            countries_raw = json.load(resp)
    except Exception as e:
        sys.exit(f"Download failed: {e}")

    country_lookup = {}
    fetch_ids = target_ids | split_extra_ids
    for feat in countries_raw["features"]:
        p = feat.get("properties", {})
        aid = _get(p, "ADM0_A3", "adm0_a3")
        if aid in fetch_ids:
            country_lookup[aid] = (feat, p)

    # ── Download map units for geometry merges ────────────────────────────────
    map_unit_lookup = {}
    merge_map_unit_ids = {mid for mids in merge_map_units.values() for mid in mids}
    if merge_map_unit_ids:
        url = NE_MAP_UNITS_URLS[resolution]
        size = "~5 MB" if resolution == "50m" else "~19 MB"
        print(f"Downloading Natural Earth {resolution} admin-0 map units ({size})…")
        try:
            with urlopen(url, timeout=60) as resp:
                map_units_raw = json.load(resp)
        except Exception as e:
            sys.exit(f"Download failed: {e}")

        for feat in map_units_raw["features"]:
            p = feat.get("properties", {})
            aid = _get(p, "ADM0_A3", "adm0_a3")
            if aid in merge_map_unit_ids:
                map_unit_lookup[aid] = (feat, p)

        missing_map_units = sorted(merge_map_unit_ids - set(map_unit_lookup))
        if missing_map_units:
            sys.exit(f"Missing Natural Earth map unit(s): {', '.join(missing_map_units)}")

    # ── Download capitals (populated places) ─────────────────────────────────
    caps_lookup = dict(MANUAL_CAPITALS)
    # Seeded first, so they beat both MANUAL_CAPITALS and Natural Earth.
    caps_lookup.update(region.get("cap_overrides", {}))
    if region.get("include_capitals"):
        print("Downloading Natural Earth populated places (~5 MB)…")
        try:
            with urlopen(NE_PLACES_URL, timeout=60) as resp:
                places_raw = json.load(resp)
        except Exception as e:
            sys.exit(f"Download failed: {e}")

        for feat in places_raw["features"]:
            p = feat.get("properties", {})
            if _get(p, "FEATURECLA", "featurecla") != "Admin-0 capital":
                continue
            aid = _get(p, "ADM0_A3", "adm0_a3")
            if aid not in target_ids or aid in caps_lookup:
                continue
            caps_lookup[aid] = {
                "name": cap_name_overrides.get(aid, _get(p, "NAME", "name", default=aid)),
                "lon":  round(float(p.get("LONGITUDE") or p.get("longitude")), 4),
                "lat":  round(float(p.get("LATITUDE")  or p.get("latitude")),  4),
            }

    # ── Build features ────────────────────────────────────────────────────────
    features = []
    for aid in region["adm0_ids"]:
        if aid not in country_lookup:
            print(f"  ✗ {aid} — not found in Natural Earth data", file=sys.stderr)
            continue

        feat, p = country_lookup[aid]
        geom = feat.get("geometry")
        if not geom:
            print(f"  ✗ {aid} — no geometry", file=sys.stderr)
            continue

        effective_clip = [[-180.0, -90.0, 180.0, 90.0]] if aid in no_clip_ids else clip_regions
        cg = clean_geom(geom, effective_clip, exclude_regions)
        if aid in clip_geometry:
            try:
                cg = shapely_clip(cg, clip_geometry[aid])
            except RuntimeError as e:
                sys.exit(f"  ✗ {aid} — clip_geometry failed: {e}")

        if aid in simplify_islands:
            try:
                cg = simplify_non_mainland(cg, simplify_islands[aid])
            except RuntimeError as e:
                sys.exit(f"  ✗ {aid} — simplify_islands failed: {e}")

        merge_ids = merge_map_units.get(aid, [])
        if merge_ids:
            if not HAS_SHAPELY:
                sys.exit(f"  ✗ {aid} — merge_map_units requires Shapely")
            merge_geoms = [cg]
            for mid in merge_ids:
                mfeat = map_unit_lookup.get(mid)
                if not mfeat or not mfeat[0].get("geometry"):
                    sys.exit(f"  ✗ {aid} — merge map unit {mid} missing from Natural Earth data")
                merge_geoms.append(clean_geom(mfeat[0]["geometry"], effective_clip, exclude_regions))
            try:
                cg = _normalize_shape(unary_union([shape(g) for g in merge_geoms]))
            except RuntimeError as e:
                sys.exit(f"  ✗ {aid} — merge_map_units failed: {e}")

        st = split_by_parent.get(aid)
        child_geom = None
        if st:
            merge_geoms = [cg]
            for mid in st.get("merge_ids", []):
                mfeat = country_lookup.get(mid)
                if not mfeat or not mfeat[0].get("geometry"):
                    sys.exit(f"  ✗ {aid} — split merge id {mid} missing from Natural Earth data")
                merge_geoms.append(clean_geom(mfeat[0]["geometry"], effective_clip, exclude_regions))
            try:
                north, south = split_at_latitude(merge_geoms, st["split_lat"])
            except RuntimeError as e:
                sys.exit(f"  ✗ {aid} — split_territories failed: {e}")
            cg, child_geom = (north, south) if st["keep"] == "south" else (south, north)

        bb = bbox_of(cg)

        output_id = id_overrides.get(aid, aid)
        name = name_overrides.get(aid) or _get(p, "ADMIN", "admin", "NAME", "name", default=aid)
        iso2 = iso2_overrides.get(aid) or _get(p, "ISO_A2", "iso_a2") or ISO2_OVERRIDES.get(aid)

        # For an id_overrides feature (e.g. FRA→GUF), the NE label properties belong to the
        # source country.
        bbox_center = [round((bb[0] + bb[2]) / 2, 4), round((bb[1] + bb[3]) / 2, 4)]
        if output_id == aid:
            lx = _get(p, "LABEL_X", "label_x")
            ly = _get(p, "LABEL_Y", "label_y")
            label_anchor = (
                [round(float(lx), 4), round(float(ly), 4)]
                if lx is not None and ly is not None
                else bbox_center
            )
        else:
            label_anchor = bbox_center

        # Keyed by output id.
        if output_id in label_anchor_overrides:
            label_anchor = label_anchor_overrides[output_id]

        cap_info = caps_lookup.get(aid)
        if output_id != aid:
            centroid = bbox_center
        elif cap_info:
            centroid = [cap_info["lon"], cap_info["lat"]]
        else:
            lon_raw = _get(p, "LONGITUDE", "longitude")
            lat_raw = _get(p, "LATITUDE",  "latitude")
            centroid = (
                [round(float(lon_raw), 4), round(float(lat_raw), 4)]
                if lon_raw is not None and lat_raw is not None
                else label_anchor
            )

        country_props = {
            "id": output_id,
            "name": name,
            "kind": "country",
            "centroid": centroid,
            "bbox": [round(v, 6) for v in bb],
            "labelAnchor": label_anchor,
        }
        if iso2:
            country_props["isoAlpha2"] = iso2

        features.append({"type": "Feature", "properties": country_props, "geometry": cg})

        if region.get("include_capitals") and aid not in skip_caps:
            if not cap_info:
                print(f"  ⚠ {aid} — no capital in populated places; skipping cap entry", file=sys.stderr)
            else:
                cap_props = {
                    "id": f"{output_id}-cap",
                    "name": cap_info["name"],
                    "kind": "capital",
                    "centroid": [cap_info["lon"], cap_info["lat"]],
                    "bbox": capital_bbox(cap_info, bb),
                    "subtitle": name,
                }
                if iso2:
                    cap_props["isoAlpha2"] = iso2
                if aid in cap_label_dir:
                    cap_props["labelDirection"] = cap_label_dir[aid]
                features.append({"type": "Feature", "properties": cap_props, "geometry": None})

        cap_note = f" + {cap_info['name']}" if cap_info and aid not in skip_caps and region.get("include_capitals") else ""
        label = output_id if output_id != aid else aid
        print(f"  ✓ {label} ({name}){cap_note}")

        if st and child_geom is not None:
            child_bb = bbox_of(child_geom)
            child_center = [round((child_bb[0] + child_bb[2]) / 2, 4),
                            round((child_bb[1] + child_bb[3]) / 2, 4)]
            child_cap = st.get("capital")
            child_props = {
                "id": st["output_id"],
                "name": st["name"],
                "kind": "country",
                "centroid": [child_cap["lon"], child_cap["lat"]] if child_cap else child_center,
                "bbox": [round(v, 6) for v in child_bb],
                "labelAnchor": st.get("label_anchor", child_center),
            }
            if st.get("iso2"):
                child_props["isoAlpha2"] = st["iso2"]
            features.append({"type": "Feature", "properties": child_props, "geometry": child_geom})

            if region.get("include_capitals") and child_cap:
                child_cap_props = {
                    "id": f'{st["output_id"]}-cap',
                    "name": child_cap["name"],
                    "kind": "capital",
                    "centroid": [child_cap["lon"], child_cap["lat"]],
                    "bbox": capital_bbox(child_cap, child_bb),
                    "subtitle": st["name"],
                }
                if st.get("iso2"):
                    child_cap_props["isoAlpha2"] = st["iso2"]
                features.append({"type": "Feature", "properties": child_cap_props, "geometry": None})

            child_note = f" + {child_cap['name']}" if child_cap else ""
            print(f'  ✓ {st["output_id"]} ({st["name"]}){child_note} [split from {aid}]')

    missing = [a for a in region["adm0_ids"] if a not in country_lookup]
    for a in missing:
        print(f"  ✗ {a} — missing from Natural Earth data", file=sys.stderr)

    if not features:
        sys.exit("No features generated.")

    out = os.path.abspath(os.path.join(SCRIPT_DIR, region["output"]))
    write_geojson({"type": "FeatureCollection", "features": features}, out)
    print(f"\nWrote {len(features)} features → {out}")
    print("Review labelAnchor values and adjust label_anchor_overrides if any look off.")
    print("Rebuild in Xcode to pick up updated geometry.")


if __name__ == "__main__":
    main()
