#!/usr/bin/env python3
"""
Reorder a paired country/state course and its matching capital course.

The route order lives in Resources/*.json, but this helper makes route edits
less error-prone by preserving existing node metadata such as cameraOverride,
distractorExcludeIds, contextPlaceIds, and startAnimationDuration.

Usage examples, from repo root:
    uv run --project Scripts/python python Scripts/python/reorder-course.py africa MAR DZA TUN ...
    uv run --project Scripts/python python Scripts/python/reorder-course.py europe ISL IRL GBR ...

Run verify_data.py after using this script.
"""

import argparse
import json
import sys
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parents[1]
RESOURCES_DIR = PROJECT_ROOT / "NameThePlace" / "Resources"

COURSE_PAIRS = {
    "africa": ("africa-countries", "africa-capitals", "-cap"),
    "asia": ("asia-countries", "asia-capitals", "-cap"),
    "europe": ("europe-countries", "europe-capitals", "-cap"),
    "north-america": ("north-america-countries", "north-america-capitals", "-cap"),
    "south-america": ("south-america-countries", "south-america-capitals", "-cap"),
    "us-states": ("us-states", "us-state-capitals", "-CAP"),
}


def _load_course(resource_name):
    path = RESOURCES_DIR / f"{resource_name}.json"
    return path, json.loads(path.read_text(encoding="utf-8"))


def _write_course(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def _validate_order(resource_name, existing_ids, requested_ids):
    duplicate_ids = sorted({place_id for place_id in requested_ids if requested_ids.count(place_id) > 1})
    missing_ids = [place_id for place_id in existing_ids if place_id not in requested_ids]
    unknown_ids = [place_id for place_id in requested_ids if place_id not in existing_ids]

    if not duplicate_ids and not missing_ids and not unknown_ids:
        return

    print(f"{resource_name}: route order must contain every existing ID exactly once.", file=sys.stderr)
    if duplicate_ids:
        print(f"  duplicate: {', '.join(duplicate_ids)}", file=sys.stderr)
    if missing_ids:
        print(f"  missing: {', '.join(missing_ids)}", file=sys.stderr)
    if unknown_ids:
        print(f"  unknown: {', '.join(unknown_ids)}", file=sys.stderr)
    raise SystemExit(1)


def _reorder_nodes(resource_name, course, requested_ids):
    existing_ids = [node["placeId"] for node in course["nodes"]]
    _validate_order(resource_name, existing_ids, requested_ids)
    nodes_by_id = {node["placeId"]: node for node in course["nodes"]}
    course["nodes"] = [nodes_by_id[place_id] for place_id in requested_ids]


def _capital_ids_for_order(capital_resource, capital_course, base_order, suffix):
    existing_capital_ids = {node["placeId"] for node in capital_course["nodes"]}
    requested_capital_ids = [f"{place_id}{suffix}" for place_id in base_order]
    requested_capital_ids = [
        place_id for place_id in requested_capital_ids if place_id in existing_capital_ids
    ]

    omitted_capital_ids = sorted(
        set(f"{place_id}{suffix}" for place_id in base_order) - existing_capital_ids
    )
    if omitted_capital_ids:
        print(
            f"{capital_resource}: omitting absent capital node(s): {', '.join(omitted_capital_ids)}"
        )

    return requested_capital_ids


def main():
    parser = argparse.ArgumentParser(
        description="Reorder a paired country/state course while preserving node metadata."
    )
    parser.add_argument(
        "course",
        choices=sorted(COURSE_PAIRS),
        help="Course pair to reorder.",
    )
    parser.add_argument(
        "place_ids",
        nargs="+",
        help="Base course place IDs in the desired route order.",
    )
    args = parser.parse_args()

    base_resource, capital_resource, capital_suffix = COURSE_PAIRS[args.course]
    base_path, base_course = _load_course(base_resource)
    capital_path, capital_course = _load_course(capital_resource)

    _reorder_nodes(base_resource, base_course, args.place_ids)
    capital_ids = _capital_ids_for_order(
        capital_resource,
        capital_course,
        args.place_ids,
        capital_suffix,
    )
    _reorder_nodes(capital_resource, capital_course, capital_ids)

    _write_course(base_path, base_course)
    _write_course(capital_path, capital_course)

    print(f"Reordered {base_resource}.json and {capital_resource}.json.")


if __name__ == "__main__":
    main()
