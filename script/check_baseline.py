#!/usr/bin/env python3
"""Compare the tracked inventory to a supplied, pinned upstream checkout."""
import argparse
import json
from pathlib import Path
import re
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("source", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
inventory = json.loads((root / "docs/feature-map.json").read_text())


def upstream(*arguments: str) -> str:
    return subprocess.check_output(["git", "-C", str(args.source), *arguments], text=True)


try:
    revision = upstream("rev-parse", "--verify", f"{inventory['baseline']}^{{commit}}").strip()
except subprocess.CalledProcessError as error:
    raise SystemExit("Baseline commit is missing from the supplied repository.") from error
if revision != inventory["baseline"]:
    raise SystemExit("Baseline must identify the exact reviewed commit.")

nav = upstream("show", f"{revision}:web/src/navigation/sidebar/sidebar-items.ts")
actual = re.findall(r'\{ id: "([^"]+)", title: "[^"]+", url: "([^"]+)", icon:', nav)
expected = [(item["id"], item["browserPath"]) for item in inventory["features"]]
assert actual == expected, "Navigation omission or reordering"
pages = sorted(path for path in upstream("ls-tree", "-r", "--name-only", revision, "--", "web/src/app").splitlines()
               if path.endswith("/page.tsx"))
assert pages == sorted(item["source"] for item in inventory["routes"]), "Page omitted"
route_statuses = {item["route"]: item["status"] for item in inventory["routes"]}
for feature in inventory["features"]:
    assert route_statuses.get(feature["browserPath"]) == feature["nativeStatus"], f"Status differs for {feature['id']}"
endpoints = re.findall(r'mux.HandleFunc\("([^"]+)"', upstream("show", f"{revision}:server/server.go"))
assert endpoints == inventory["endpoints"], "API handler omitted"
copied = json.loads((root / "Sources/NetworkPNTRCore/Resources/feature-map.json").read_text())
assert copied == inventory, "Native catalog and tracked parity inventory differ"
print(json.dumps({"baseline": revision, "navigation_features": len(actual), "page_routes": len(pages), "api_handlers": len(endpoints), "inventory_parity": True, "native_workflow_parity": "pending"}, indent=2))
