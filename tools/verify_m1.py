#!/usr/bin/env python3
"""
verify_m1.py
Runs the complete automated verification suite for Hablox v1:
1. Official luau-analyze strict typechecking across all pure Luau modules & tests
2. Official luau-analyze syntax check across every .luau script in src/
3. Official Luau VM execution of tests/run_tests.luau
4. .rbxlx place build + full Roblox DataModel require() graph resolution check
"""

import glob
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def run(cmd, desc):
    print(f"=== {desc} ===")
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.stdout:
        print(res.stdout.rstrip())
    if res.stderr:
        print(res.stderr.rstrip(), file=sys.stderr)
    if res.returncode != 0:
        print(f"FAILED: {desc} (exit {res.returncode})", file=sys.stderr)
        sys.exit(res.returncode)


def verify_rbxlx_requires(rbxlx_path):
    print(f"=== Verifying Roblox DataModel require() graph in {rbxlx_path} ===")
    tree = ET.parse(rbxlx_path)
    root = tree.getroot()
    parent_map, name_map, children_map = {}, {}, {}

    def walk(el, path=""):
        for item in el.findall("Item"):
            props = item.find("Properties")
            name = next(
                (s.text or "" for s in props.findall("string") if s.attrib.get("name") == "Name"),
                "",
            )
            cur_path = f"{path}/{name}" if path else name
            name_map[item] = (name, item.attrib.get("class"), cur_path)
            children_map[item] = {}
            parent_map[item] = el
            if el in children_map:
                children_map[el][name] = item
            walk(item, cur_path)

    walk(root)
    errors, checked = [], 0
    for item, (_name, cls, path) in name_map.items():
        if cls not in ("Script", "LocalScript", "ModuleScript"):
            continue
        src = next(
            (
                ps.text or ""
                for ps in item.find("Properties").findall("ProtectedString")
                if ps.attrib.get("name") == "Source"
            ),
            "",
        )
        for m in re.finditer(r"require\(([^)]+)\)", src):
            arg = m.group(1).strip()
            checked += 1
            if arg.startswith('"') or arg.startswith("'"):
                cur = parent_map[item]
                for p in arg.strip("\"'").split("/"):
                    if p == ".":
                        continue
                    cur = parent_map.get(cur) if p == ".." else children_map.get(cur, {}).get(p)
                    if cur is None:
                        errors.append(f"{path}: unresolved string require({arg})")
                        break
            elif arg.startswith("Shared."):
                cur = next(
                    (it for it, (_, _, p) in name_map.items() if p == "ReplicatedStorage/Shared"),
                    None,
                )
                for p in arg.split(".")[1:]:
                    cur = children_map.get(cur, {}).get(p) if cur is not None else None
                    if cur is None:
                        errors.append(f"{path}: unresolved Shared require({arg})")
                        break
            elif arg.startswith("script."):
                cur = item
                for p in arg.split(".")[1:]:
                    cur = parent_map.get(cur) if p == "Parent" else children_map.get(cur, {}).get(p)
                    if cur is None:
                        errors.append(f"{path}: unresolved script require({arg})")
                        break
            else:
                errors.append(f"{path}: unrecognized require pattern require({arg})")

    if errors:
        for e in errors:
            print("  ERROR:", e, file=sys.stderr)
        sys.exit(1)
    print(f"OK: All {checked} require() calls resolved cleanly in DataModel.")


def main():
    luau_analyze = ".tools/bin/luau-analyze"
    luau_vm = ".tools/bin/luau"

    strict_targets = sorted(glob.glob("src/shared/**/*.luau", recursive=True)) + [
        "src/server/Security/Validator.luau",
        "src/server/Security/RateLimiter.luau",
        "src/server/Room/RoomState.luau",
        "src/server/Room/RoomManager.luau",
        "tests/TestHarness.luau",
        "tests/run_tests.luau",
    ]
    run([luau_analyze] + strict_targets, "1. Official luau-analyze Strict Typecheck")

    print("=== 2. Luau Syntax Check on All Scripts in src/ ===")
    all_src = sorted(glob.glob("src/**/*.luau", recursive=True))
    for path in all_src:
        res = subprocess.run([luau_analyze, "--mode=nocheck", path], capture_output=True, text=True)
        combined = (res.stdout or "") + (res.stderr or "")
        if "SyntaxError" in combined:
            print(f"SYNTAX ERROR in {path}:\n{combined}", file=sys.stderr)
            sys.exit(1)
    print(f"OK: {len(all_src)} Luau scripts parsed with zero syntax errors.")

    run([luau_vm, "tests/run_tests.luau"], "3. Automated Luau Test Suite")
    run(
        ["python3", "tools/build_rbxlx.py", "default.project.json", "workspace_processed/hablox-v1-m1.rbxlx"],
        "4. Build Studio-Ready .rbxlx Place",
    )
    verify_rbxlx_requires("workspace_processed/hablox-v1-m1.rbxlx")
    print("\nALL VERIFICATION GATES PASSED.")


if __name__ == "__main__":
    main()
