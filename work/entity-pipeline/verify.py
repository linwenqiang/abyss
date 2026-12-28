import argparse
import json
from pathlib import Path

from checks import POOL
from pipeline import inspect_plan, load


def main():
    parser = argparse.ArgumentParser(description="Inspect offline content plans")
    parser.add_argument("plans", nargs="+", type=Path)
    parser.add_argument('--require-evidence', action='store_true')
    args = parser.parse_args()
    failed = False
    for path in args.plans:
        try:
            report = inspect_plan(load(path), POOL, evidence_root=path.parent)
        except (ValueError, OSError) as exc:
            parser.error(f"{path}: {exc}")
        print(json.dumps(report, ensure_ascii=False))
        failed |= bool(report["failures"]) or (args.require_evidence and report["native"] == "candidate")
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
