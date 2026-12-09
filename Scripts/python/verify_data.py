#!/usr/bin/env python3
"""
Drift guard for the generated data pipeline and Resource course configuration.

Regenerates every committed data file from its generator (against the pinned
NE_REF Natural Earth release) into a temp file, then byte-compares it to the
copy on disk. Also verifies that top-level Resources/*.json config files are
written with the canonical pretty-printed JSON serializer and that paired
country/state + capital courses stay in matching route order. Exits non-zero
if any file differs.

The generators are the single source of truth for everything under
NameThePlace/Resources/ that they produce — those files must never be edited by
hand. If this check fails, it's one of:
  • someone hand-edited a generated file  → move the change into the generator's
    config (e.g. label_anchor_overrides / the STATES dict) and regenerate; or
  • NE_REF was bumped                      → regenerate and commit the new data.

Covers: generate-country-places.py (all regions), generate-us-states.py,
generate-canada-provinces.py, generate-uk-counties.py,
generate-welsh-counties.py, generate-scotland-councils.py,
generate-ireland-counties.py, generate-ireland-border.py,
generate-world-land.py, generate-lakes.py, pretty-printing for top-level
Resources/*.json, and paired course route alignment.

Usage (from project root):
    uv run --project Scripts/python python Scripts/python/verify_data.py
    uv run --project Scripts/python python Scripts/python/verify_data.py --quick
    uv run --project Scripts/python python Scripts/python/verify_data.py --target asia-places.geojson
"""

import argparse
import contextlib
import difflib
import importlib.util
import io
import json
import os
import sys
import tempfile
from pathlib import Path

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = Path(SCRIPT_DIR).parents[1]
RESOURCES_DIR = PROJECT_ROOT / "NameThePlace" / "Resources"
sys.path.insert(0, SCRIPT_DIR)  # let generator modules import geojson_format

COURSE_PAIRS = [
    ("africa-countries", "africa-capitals", "mcqCountryName", "mcqCapitalName", "-cap"),
    ("asia-countries", "asia-capitals", "mcqCountryName", "mcqCapitalName", "-cap"),
    ("europe-countries", "europe-capitals", "mcqCountryName", "mcqCapitalName", "-cap"),
    ("north-america-countries", "north-america-capitals", "mcqCountryName", "mcqCapitalName", "-cap"),
    ("oceania-countries", "oceania-capitals", "mcqCountryName", "mcqCapitalName", "-cap"),
    ("south-america-countries", "south-america-capitals", "mcqCountryName", "mcqCapitalName", "-cap"),
    ("us-states", "us-state-capitals", "mcqStateName", "mcqStateCapitalName", "-CAP"),
    ("canada-provinces", "canada-province-capitals", "mcqRegionName", "mcqRegionCapitalName", "-CAP"),
]


def _load(module_name, filename):
    spec = importlib.util.spec_from_file_location(
        module_name, os.path.join(SCRIPT_DIR, filename)
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _run_quiet(fn):
    """Run a generator's main(), silencing its output; re-raise real failures."""
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        try:
            fn()
        except SystemExit as e:  # generators sys.exit(msg) on download/build errors
            if e.code:
                raise RuntimeError(f"generator aborted: {e.code}") from e


def _targets():
    """Yield (label, committed_path, regenerate_into) for every generated file.

    regenerate_into(tmp_path) points the generator's output at tmp_path and runs it.
    """
    country = _load("gen_country", "generate-country-places.py")
    for region_key, cfg in country.REGIONS.items():
        committed = os.path.abspath(os.path.join(SCRIPT_DIR, cfg["output"]))

        def regen(tmp, _key=region_key, _cfg=cfg):
            _cfg["output"] = tmp  # main() joins SCRIPT_DIR with this; abs stays abs
            sys.argv = ["generate-country-places.py", _key]
            _run_quiet(country.main)

        yield (os.path.basename(committed), committed, regen)

    us = _load("gen_us", "generate-us-states.py")

    def regen_us(tmp):
        us.OUTPUT = tmp
        _run_quiet(us.main)

    yield (os.path.basename(os.path.abspath(us.OUTPUT)), os.path.abspath(us.OUTPUT), regen_us)

    canada = _load("gen_canada", "generate-canada-provinces.py")

    def regen_canada(tmp):
        canada.OUTPUT = tmp
        _run_quiet(canada.main)

    yield (
        os.path.basename(os.path.abspath(canada.OUTPUT)),
        os.path.abspath(canada.OUTPUT),
        regen_canada,
    )

    uk_counties = _load("gen_uk_counties", "generate-uk-counties.py")

    def regen_uk_counties(tmp):
        uk_counties.OUTPUT = tmp
        _run_quiet(uk_counties.main)

    yield (
        os.path.basename(os.path.abspath(uk_counties.OUTPUT)),
        os.path.abspath(uk_counties.OUTPUT),
        regen_uk_counties,
    )

    welsh_counties = _load("gen_welsh_counties", "generate-welsh-counties.py")

    def regen_welsh_counties(tmp):
        welsh_counties.OUTPUT = tmp
        _run_quiet(welsh_counties.main)

    yield (
        os.path.basename(os.path.abspath(welsh_counties.OUTPUT)),
        os.path.abspath(welsh_counties.OUTPUT),
        regen_welsh_counties,
    )

    scotland_councils = _load("gen_scotland_councils", "generate-scotland-councils.py")

    def regen_scotland_councils(tmp):
        scotland_councils.OUTPUT = tmp
        _run_quiet(scotland_councils.main)

    yield (
        os.path.basename(os.path.abspath(scotland_councils.OUTPUT)),
        os.path.abspath(scotland_councils.OUTPUT),
        regen_scotland_councils,
    )

    ireland_counties = _load("gen_ireland_counties", "generate-ireland-counties.py")

    def regen_ireland_counties(tmp):
        ireland_counties.OUTPUT = tmp
        _run_quiet(ireland_counties.main)

    yield (
        os.path.basename(os.path.abspath(ireland_counties.OUTPUT)),
        os.path.abspath(ireland_counties.OUTPUT),
        regen_ireland_counties,
    )

    ireland_border = _load("gen_ireland_border", "generate-ireland-border.py")

    def regen_ireland_border(tmp):
        ireland_border.OUTPUT = tmp
        _run_quiet(ireland_border.main)

    yield (
        os.path.basename(os.path.abspath(ireland_border.OUTPUT)),
        os.path.abspath(ireland_border.OUTPUT),
        regen_ireland_border,
    )

    world = _load("gen_world", "generate-world-land.py")

    def regen_world(tmp):
        world.OUTPUT = tmp
        _run_quiet(world.main)

    yield (os.path.basename(world.OUTPUT), world.OUTPUT, regen_world)

    lakes = _load("gen_lakes", "generate-lakes.py")

    def regen_lakes(tmp):
        lakes.OUTPUT = tmp
        _run_quiet(lakes.main)

    yield (os.path.basename(lakes.OUTPUT), lakes.OUTPUT, regen_lakes)


def _formatted_json(data):
    return json.dumps(data, ensure_ascii=False, indent=2).encode() + b"\n"


def _resource_json_paths():
    """Every hand-authored course JSON under Resources/ (recursing subfolders),
    excluding the asset catalog's own Contents.json files and the icon.json
    inside Icon Composer's .icon bundles (both are Xcode's own format)."""
    return [
        p
        for p in RESOURCES_DIR.rglob("*.json")
        if "Assets.xcassets" not in p.parts
        and not any(part.endswith(".icon") for part in p.parts)
    ]


def _load_resource_json(resource_name):
    matches = [p for p in _resource_json_paths() if p.stem == resource_name]
    if not matches:
        raise FileNotFoundError(f"{resource_name}.json not found under {RESOURCES_DIR}")
    return json.loads(matches[0].read_bytes())


def _verify_json_format():
    """Return top-level Resource JSON files that are not canonically formatted."""
    failures = []
    for path in sorted(_resource_json_paths()):
        label = path.name
        try:
            committed = path.read_bytes()
            data = json.loads(committed)
        except Exception as e:  # noqa: BLE001 — report malformed config files
            print(f"  ✗ {label} — JSON parse error: {e}")
            failures.append(label)
            continue

        formatted = _formatted_json(data)
        if committed == formatted:
            print(f"  ✓ {label}")
            continue

        failures.append(label)
        diff = list(
            difflib.unified_diff(
                committed.decode().splitlines(),
                formatted.decode().splitlines(),
                fromfile=f"committed/{label}",
                tofile=f"formatted/{label}",
                lineterm="",
            )
        )
        changed = sum(1 for l in diff if l[:1] in "+-" and l[:2] not in ("+++", "---"))
        print(f"  ✗ {label} — NOT PRETTY-PRINTED ({changed} changed line(s)); first hunk:")
        for line in diff[:12]:
            print(f"      {line}")

    return failures


def _node_place_id(node):
    return node.get("placeId")


def _verify_course_pair(
    base_resource,
    capital_resource,
    base_question_type,
    capital_question_type,
    capital_suffix,
):
    """Return failures for one country/state course and its matching capital course."""
    failures = []
    label = f"{base_resource}.json ↔ {capital_resource}.json"
    try:
        base_course = _load_resource_json(base_resource)
        capital_course = _load_resource_json(capital_resource)
    except Exception as e:  # noqa: BLE001 — report malformed or missing course files
        print(f"  ✗ {label} — course load error: {e}")
        return [label]

    base_nodes = base_course.get("nodes", [])
    capital_nodes = capital_course.get("nodes", [])
    failed = False
    if base_course.get("backgroundExcludeIds", []) != capital_course.get("backgroundExcludeIds", []):
        print(f"  ✗ {label} — backgroundExcludeIds differ")
        failed = True

    base_ids = [_node_place_id(node) for node in base_nodes]
    base_nodes_by_id = {_node_place_id(node): node for node in base_nodes}
    capital_base_ids = []
    mismatches = []
    for index, base_node in enumerate(base_nodes):
        if base_node.get("questionType") != base_question_type:
            mismatches.append(
                f"base node {index}: {base_node.get('placeId')!r} questionType is "
                f"{base_node.get('questionType')!r}, expected {base_question_type!r}"
            )

    for index, capital_node in enumerate(capital_nodes):
        capital_id = _node_place_id(capital_node)
        context_ids = capital_node.get("contextPlaceIds")
        base_id = context_ids[0] if isinstance(context_ids, list) and len(context_ids) == 1 else None
        capital_base_ids.append(base_id)
        expected_capital_id = f"{base_id}{capital_suffix}" if base_id is not None else None

        if capital_node.get("questionType") != capital_question_type:
            mismatches.append(
                f"capital node {index}: {capital_id} questionType is "
                f"{capital_node.get('questionType')!r}, "
                f"expected {capital_question_type!r}"
            )
        if capital_id != expected_capital_id:
            mismatches.append(
                f"capital node {index}: placeId is {capital_id!r}, expected {expected_capital_id!r}"
            )
        if context_ids != [base_id]:
            mismatches.append(
                f"capital node {index}: contextPlaceIds is {context_ids!r}, "
                f"expected [{base_id!r}]"
            )
        base_node = base_nodes_by_id.get(base_id)
        if (
            base_node is not None
            and capital_node.get("startAnimationDuration")
            != base_node.get("startAnimationDuration")
        ):
            mismatches.append(
                f"capital node {index}: startAnimationDuration is "
                f"{capital_node.get('startAnimationDuration')!r}, "
                f"expected {base_node.get('startAnimationDuration')!r}"
            )

    expected_capital_base_ids = [base_id for base_id in base_ids if base_id in set(capital_base_ids)]
    if capital_base_ids != expected_capital_base_ids:
        mismatches.append(
            f"capital route order is {capital_base_ids!r}, expected ordered subset "
            f"{expected_capital_base_ids!r}"
        )

    if mismatches:
        failed = True
        print(f"  ✗ {label} — route mismatch:")
        for mismatch in mismatches[:6]:
            print(f"      {mismatch}")
        if len(mismatches) > 6:
            print(f"      … {len(mismatches) - 6} more mismatch(es)")

    if failed:
        failures.append(label)
    else:
        print(f"  ✓ {label}")
    return failures


def _verify_course_pairs():
    failures = []
    for pair in COURSE_PAIRS:
        failures.extend(_verify_course_pair(*pair))
    return failures


def _parse_args():
    parser = argparse.ArgumentParser(
        description="Verify Resource JSON formatting, paired course routes, and generated data drift."
    )
    parser.add_argument(
        "--quick",
        action="store_true",
        help="Run only Resource JSON formatting and paired route checks.",
    )
    parser.add_argument(
        "--skip-generated",
        action="store_true",
        help="Alias for --quick; skip generated GeoJSON drift checks.",
    )
    parser.add_argument(
        "--target",
        action="append",
        default=[],
        metavar="FILENAME",
        help=(
            "Only run generated drift checks for this output filename, e.g. "
            "asia-places.geojson. May be repeated."
        ),
    )
    args = parser.parse_args()
    if (args.quick or args.skip_generated) and args.target:
        parser.error("--target cannot be combined with --quick/--skip-generated")
    return args


def _generated_labels():
    """Set of every output filename the generators know how to produce."""
    return {label for label, *_ in _targets()}


def _verify_generated_data(targets):
    tmp_dir = tempfile.mkdtemp(prefix="verify_data_")
    failures = []

    target_labels = set(targets)
    for label, committed, regen in _targets():
        if target_labels and label not in target_labels:
            continue
        tmp = os.path.join(tmp_dir, label)
        try:
            regen(tmp)
        except Exception as e:  # noqa: BLE001 — surface any generator failure per file
            print(f"  ✗ {label} — generator error: {e}")
            failures.append(label)
            continue

        want = open(committed, "rb").read() if os.path.exists(committed) else None
        got = open(tmp, "rb").read()
        if want == got:
            print(f"  ✓ {label}")
            continue

        failures.append(label)
        if want is None:
            print(f"  ✗ {label} — no committed file at {committed}")
            continue
        diff = list(
            difflib.unified_diff(
                want.decode().splitlines(),
                got.decode().splitlines(),
                fromfile=f"committed/{label}",
                tofile=f"regenerated/{label}",
                lineterm="",
            )
        )
        changed = sum(1 for l in diff if l[:1] in "+-" and l[:2] not in ("+++", "---"))
        print(f"  ✗ {label} — DRIFT ({changed} changed line(s)); first hunk:")
        for line in diff[:12]:
            print(f"      {line}")

    return failures


def main():
    args = _parse_args()
    failures = []

    if args.target:
        valid = _generated_labels()
        unknown = sorted(set(args.target) - valid)
        if unknown:
            print(f"error: no such generated target(s): {', '.join(unknown)}")
            print(f"       valid --target values: {', '.join(sorted(valid))}")
            return 2

    print("Checking Resource JSON formatting...")
    failures.extend(_verify_json_format())
    print()

    print("Checking paired course route order...")
    failures.extend(_verify_course_pairs())
    print()

    skip_generated = args.quick or args.skip_generated
    if skip_generated:
        print("Skipping generated data drift checks (--quick).")
    elif args.target:
        print(f"Checking generated data drift ({', '.join(args.target)})...")
        failures.extend(_verify_generated_data(args.target))
    else:
        print("Checking generated data drift...")
        failures.extend(_verify_generated_data(args.target))

    print()
    if failures:
        print(f"DRIFT DETECTED in {len(failures)} file(s): {', '.join(failures)}")
        print(
            "Generated data or JSON formatting is out of sync with the canonical "
            "pipeline — see module docstring."
        )
        return 1
    if skip_generated:
        print("JSON config files are formatted and paired course routes match. ✓")
    elif args.target:
        print("Selected generated data files match their generators. ✓")
    else:
        print("All generated data files match their generators and JSON config files are formatted. ✓")
    return 0


if __name__ == "__main__":
    sys.exit(main())
