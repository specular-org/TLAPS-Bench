"""Render the pinned PirateShip model with explicit compatibility edits and protocol corrections."""

import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def render(rule_files: list[str]) -> str:
    """Apply each rule of the given files, in order, to the pinned upstream source."""
    metadata = json.loads((ROOT / "upstream.json").read_text())
    raw = (ROOT / "upstream/pirateship.tla").read_bytes()
    if hashlib.sha256(raw).hexdigest() != metadata["files"]["upstream/pirateship.tla"]["sha256"]:
        raise SystemExit("The imported source differs from its pinned hash.")
    text = raw.decode()
    for name in rule_files:
        for index, rule in enumerate(json.loads((ROOT / name).read_text()), 1):
            if text.count(rule["before"]) != 1:
                raise SystemExit(f"Rule {index} of {name} must match exactly once.")
            text = text.replace(rule["before"], rule["after"])
    return text


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    model = json.loads((ROOT / "upstream.json").read_text())["proof_model"]
    rendered = render(model["rules"]).encode()
    if hashlib.sha256(rendered).hexdigest() != model["sha256"]:
        raise SystemExit("The rendered model differs from its recorded hash.")
    target = ROOT / model["file"]
    if args.check:
        if target.read_bytes() != rendered:
            raise SystemExit("The committed model differs from its rendering.")
        print("PirateShip model rendering matches.")
    else:
        target.write_bytes(rendered)


if __name__ == "__main__":
    main()
