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
generate-world-land.py, pretty-printing for top-level Resources/*.json, and
paired course route alignment.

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
    ("south-america-countries", "south-america-capitals", "mcqCountryName", "mcqCapitalName", "-cap"),
    ("us-states", "us-state-capitals", "mcqStateName", "mcqStateCapitalName", "-CAP"),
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

    world = _load("gen_world", "generate-world-land.py")

    def regen_world(tmp):
        world.OUTPUT = tmp
        _run_quiet(world.main)

    yield (os.path.basename(world.OUTPUT), world.OUTPUT, regen_world)


def _formatted_json(data):
    return json.dumps(data, ensure_ascii=False, indent=2).encode() + b"\n"


def _load_resource_json(resource_name):
    return json.loads((RESOURCES_DIR / f"{resource_name}.json").read_bytes())


def _verify_json_format():
    """Return top-level Resource JSON files that are not canonically formatted."""
    failures = []
    for path in sorted(RESOURCES_DIR.glob("*.json")):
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
    base_start_points = base_course.get("startPoints")
    capital_start_points = capital_course.get("startPoints")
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

    if base_start_points is None and capital_start_points is not None:
        print(f"  ✗ {label} — startPoints exist only in capital course")
        failed = True
    elif base_start_points is not None and capital_start_points is None:
        print(f"  ✗ {label} — startPoints exist only in base course")
        failed = True
    elif base_start_points is not None and capital_start_points is not None:
        start_point_mismatches = []
        if len(base_start_points) != len(capital_start_points):
            start_point_mismatches.append(
                f"count is {len(capital_start_points)}, expected {len(base_start_points)}"
            )

        for index, (base_start, capital_start) in enumerate(
            zip(base_start_points, capital_start_points)
        ):
            base_index = base_start.get("nodeIndex")
            capital_index = capital_start.get("nodeIndex")
            base_start_id = (
                base_ids[base_index]
                if isinstance(base_index, int) and 0 <= base_index < len(base_ids)
                else None
            )
            capital_start_base_id = (
                capital_base_ids[capital_index]
                if isinstance(capital_index, int) and 0 <= capital_index < len(capital_base_ids)
                else None
            )

            if base_start.get("name") != capital_start.get("name"):
                start_point_mismatches.append(
                    f"startPoint {index}: name is {capital_start.get('name')!r}, "
                    f"expected {base_start.get('name')!r}"
                )
            if capital_start_base_id != base_start_id:
                start_point_mismatches.append(
                    f"startPoint {index} ({base_start.get('name')!r}): resolves to "
                    f"{capital_start_base_id!r}, expected {base_start_id!r}"
                )

        if start_point_mismatches:
            failed = True
            print(f"  ✗ {label} — startPoints mismatch:")
            for mismatch in start_point_mismatches[:6]:
                print(f"      {mismatch}")
            if len(start_point_mismatches) > 6:
                print(f"      … {len(start_point_mismatches) - 6} more mismatch(es)")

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


def _verify_generated_data(targets):
    tmp_dir = tempfile.mkdtemp(prefix="verify_data_")
    failures = []

    target_labels = set(targets)
    found_labels = set()
    for label, committed, regen in _targets():
        if target_labels and label not in target_labels:
            continue
        found_labels.add(label)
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

    unknown_labels = sorted(target_labels - found_labels)
    if unknown_labels:
        print(f"  ✗ unknown generated target(s): {', '.join(unknown_labels)}")
        failures.extend(unknown_labels)

    return failures


def main():
    args = _parse_args()
    failures = []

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
