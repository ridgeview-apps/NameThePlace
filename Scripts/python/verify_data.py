#!/usr/bin/env python3
"""
Drift guard for the generated data pipeline and Resource JSON formatting.

Regenerates every committed data file from its generator (against the pinned
NE_REF Natural Earth release) into a temp file, then byte-compares it to the
copy on disk. Also verifies that top-level Resources/*.json config files are
written with the canonical pretty-printed JSON serializer. Exits non-zero if
any file differs.

The generators are the single source of truth for everything under
NameThePlace/Resources/ that they produce — those files must never be edited by
hand. If this check fails, it's one of:
  • someone hand-edited a generated file  → move the change into the generator's
    config (e.g. label_anchor_overrides / the STATES dict) and regenerate; or
  • NE_REF was bumped                      → regenerate and commit the new data.

Covers: generate-country-places.py (all regions), generate-us-states.py,
generate-world-land.py, and pretty-printing for top-level Resources/*.json.

Usage (from project root):
    uv run --project Scripts/python python Scripts/python/verify_data.py
"""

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


def main():
    tmp_dir = tempfile.mkdtemp(prefix="verify_data_")
    failures = []

    print("Checking Resource JSON formatting...")
    failures.extend(_verify_json_format())
    print()

    print("Checking generated data drift...")
    for label, committed, regen in _targets():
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

    print()
    if failures:
        print(f"DRIFT DETECTED in {len(failures)} file(s): {', '.join(failures)}")
        print(
            "Generated data or JSON formatting is out of sync with the canonical "
            "pipeline — see module docstring."
        )
        return 1
    print("All generated data files match their generators and JSON config files are formatted. ✓")
    return 0


if __name__ == "__main__":
    sys.exit(main())
