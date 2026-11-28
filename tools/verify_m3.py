#!/usr/bin/env python3
"""
verify_m3.py
Complete 6-gate automated verification suite for Hablox v1 Milestone 3:
  1. Official luau-analyze strict typecheck across ALL pure-Luau shared, server, and test modules
  2. Official luau-analyze --mode=nocheck syntax check across EVERY .luau script in src/
  3. Official Luau VM execution of tests/run_tests.luau (M1 + M2 + M3 unit & integration suites)
  4. Build Studio-ready workspace_processed/hablox-v1-m3.rbxlx place file
  5. Independent XML DataModel require() graph resolution check across every script in the built .rbxlx
  6. Cross-module Constants, RemoteNames, ClassicTheme, RoomStyles, FurniCatalog & Main.client method static audit
"""

import glob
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
    print(f"=== 5. Verifying Roblox DataModel require() graph in {rbxlx_path} ===")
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
    errors, checked, script_count = [], 0, 0
    for item, (_name, cls, path) in name_map.items():
        if cls not in ("Script", "LocalScript", "ModuleScript"):
            continue
        script_count += 1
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
    print(f"OK: All {checked} require() calls resolved cleanly across {script_count} DataModel scripts.")


def verify_cross_module_symbols():
    print("=== 6. Cross-Module Symbol & Client Method Static Audit ===")

    def strip_comments(src):
        src = re.sub(r"--\[\[.*?\]\]", "", src, flags=re.S)
        src = re.sub(r"--[^\n]*", "", src)
        return src

    def extract_keys(path, prefix):
        txt = strip_comments(open(path).read())
        keys = set(re.findall(rf"{re.escape(prefix)}\.([A-Za-z0-9_]+)\s*=", txt))
        m = re.search(rf"{re.escape(prefix)}\s*=\s*table\.freeze\(\{{(.*?)\}}\)", txt, re.S)
        if m:
            keys |= set(re.findall(r"^\s*([A-Za-z0-9_]+)\s*=", m.group(1), re.M))
        return keys

    def extract_methods(path, mod):
        txt = strip_comments(open(path).read())
        methods = set(re.findall(rf"function\s+{re.escape(mod)}[.:]([A-Za-z0-9_]+)\s*\(", txt))
        methods |= set(re.findall(r"^\s*([A-Za-z0-9_]+)\s*=\s*function\(", txt, re.M))
        return methods

    errors = []
    const_keys = extract_keys("src/shared/Config/Constants.luau", "Constants")
    remote_keys = extract_keys("src/shared/Net/PacketSchemas.luau", "PacketSchemas.RemoteNames")
    theme_colors = extract_keys("src/client/UI/ClassicTheme.luau", "ClassicTheme.Colors")
    theme_funcs = extract_methods("src/client/UI/ClassicTheme.luau", "ClassicTheme") | {
        "Colors",
        "FontMain",
        "FontBold",
    }

    for path in sorted(glob.glob("src/**/*.luau", recursive=True)):
        txt = strip_comments(open(path).read())
        for k in re.findall(r"\bConstants\.([A-Za-z0-9_]+)", txt):
            if k not in const_keys:
                errors.append(f"{path}: unknown Constants.{k}")
        for k in re.findall(r"RemoteNames\.([A-Za-z0-9_]+)", txt):
            if k not in remote_keys:
                errors.append(f"{path}: unknown RemoteNames.{k}")
        for k in re.findall(r"ClassicTheme\.Colors\.([A-Za-z0-9_]+)", txt):
            if k not in theme_colors:
                errors.append(f"{path}: unknown ClassicTheme.Colors.{k}")
        for k in re.findall(r"ClassicTheme\.([A-Za-z0-9_]+)", txt):
            if k not in theme_funcs:
                errors.append(f"{path}: unknown ClassicTheme.{k}")

    main_txt = strip_comments(open("src/client/Main.client.luau").read())
    var_to_file = {
        "camera": ("src/client/Render/CameraController.luau", "CameraController"),
        "renderer": ("src/client/Render/RoomRenderer.luau", "RoomRenderer"),
        "windowManager": ("src/client/UI/WindowManager.luau", "WindowManager"),
        "chatBubbles": ("src/client/UI/ChatBubbles.luau", "ChatBubbles"),
        "hotelView": ("src/client/UI/HotelView.luau", "HotelView"),
        "navigator": ("src/client/UI/NavigatorWindow.luau", "NavigatorWindow"),
        "wardrobe": ("src/client/UI/WardrobeWindow.luau", "WardrobeWindow"),
        "badgeWindow": ("src/client/UI/BadgeWindow.luau", "BadgeWindow"),
        "handWindow": ("src/client/UI/HandWindow.luau", "HandWindow"),
        "catalogWindow": ("src/client/UI/CatalogWindow.luau", "CatalogWindow"),
        "purseWindow": ("src/client/UI/PurseWindow.luau", "PurseWindow"),
        "consoleWindow": ("src/client/UI/ConsoleWindow.luau", "ConsoleWindow"),
        "tradeWindow": ("src/client/UI/TradeWindow.luau", "TradeWindow"),
        "roomSettingsWindow": ("src/client/UI/RoomSettingsWindow.luau", "RoomSettingsWindow"),
        "infoStand": ("src/client/UI/InfoStand.luau", "InfoStand"),
        "furniStand": ("src/client/UI/FurniStand.luau", "FurniStand"),
        "roomInfo": ("src/client/UI/RoomInfoWindow.luau", "RoomInfoWindow"),
        "toolbar": ("src/client/UI/Toolbar.luau", "Toolbar"),
        "inputController": ("src/client/Input/RoomInputController.luau", "RoomInputController"),
        "net": ("src/client/Net/ClientNet.luau", "ClientNet"),
    }
    for var, (fpath, mod) in var_to_file.items():
        avail = extract_methods(fpath, mod)
        for m in re.findall(rf"\b{var}:([A-Za-z0-9_]+)\s*\(", main_txt):
            if m not in avail:
                errors.append(f"Main.client.luau: unknown {var}:{m}() (not in {fpath})")

    # 7. Roblox Enum, Client Animator/Furni Call-Site, and RealV7 Atlas Sprite Key Audit
    valid_enums = {
        "ResamplerMode": {"Default", "Pixelated"},
        "Font": {"GothamBold", "Code", "SourceSansItalic", "SourceSans", "SourceSansBold", "Legacy"},
        "TextXAlignment": {"Left", "Center", "Right"},
        "TextYAlignment": {"Top", "Center", "Bottom"},
        "TextTruncate": {"None", "AtEnd", "SplitWord"},
        "SortOrder": {"LayoutOrder", "Name"},
        "ScaleType": {"Stretch", "Slice", "Tile", "Fit", "Crop"},
        "ScrollingDirection": {"X", "Y", "XY"},
        "CoreGuiType": {"All", "PlayerList", "Health", "Backpack", "Chat", "EmotesMenu", "SelfView", "Captures"},
        "ZIndexBehavior": {"Global", "Sibling"},
        "UserInputType": {"Keyboard", "MouseButton1", "MouseButton2", "MouseButton3", "MouseMovement", "MouseWheel", "Touch"},
        "KeyCode": {"Z", "R", "Escape", "Return", "Space", "LeftShift", "RightShift"},
        "TextChatMessageStatus": {"Success", "Unknown", "Sending", "TextFilterFailed", "Floodchecked", "InvalidPrivacySettings", "InvalidTextChannelPermissions", "MessageTooLong"},
        "TextFilterContext": {"PublicChat", "PrivateChat"},
    }
    for path in sorted(glob.glob("src/**/*.luau", recursive=True)):
        with open(path) as f:
            for lineno, line in enumerate(f, 1):
                for ec, ev in re.findall(r"\bEnum\.([A-Za-z0-9_]+)\.([A-Za-z0-9_]+)", line):
                    if ec not in valid_enums or ev not in valid_enums[ec]:
                        errors.append(f"{path}:{lineno}: invalid Roblox Enum.{ec}.{ev}")

    # Verify AvatarAnimator calls in AvatarView.luau & FurniPlacement/IsoCoord calls in FurniView.luau
    anim_methods = extract_methods("src/shared/Avatar/AvatarAnimator.luau", "AvatarAnimator")
    with open("src/client/Avatar/AvatarView.luau") as f:
        av_txt = f.read()
    for m in re.findall(r"\b(?:self\._animator|animator)[.:]([A-Za-z0-9_]+)\s*\(", av_txt):
        if m not in anim_methods:
            errors.append(f"AvatarView.luau: unknown AvatarAnimator method '{m}'")
    for m in re.findall(r"\bAvatarAnimator\.([A-Za-z0-9_]+)\s*\(", av_txt):
        if m not in anim_methods:
            errors.append(f"AvatarView.luau: unknown AvatarAnimator.{m}()")

    # Verify every literal atlas sprite key passed to RealV7SpriteCache exists in RealV7AtlasMeta.luau
    with open("src/shared/Assets/RealV7AtlasMeta.luau") as f:
        meta_txt = f.read()
    atlas_map = {}
    cur_atlas = None
    for line in meta_txt.splitlines():
        am = re.match(r"\s*([a-z_]+)\s*=\s*freezeAtlas\(\{", line)
        if am:
            cur_atlas = am.group(1)
            atlas_map[cur_atlas] = set()
        elif cur_atlas is not None:
            km = re.search(r'\["([^"]+)"\]\s*=\s*r\(', line)
            if km:
                atlas_map[cur_atlas].add(km.group(1))
    for path in sorted(glob.glob("src/client/**/*.luau", recursive=True)):
        with open(path) as f:
            for lineno, line in enumerate(f, 1):
                for m in re.finditer(r'(?:applySprite|createSpriteLabel)\([^,]+,\s*"([^"]+)",\s*"([^"]+)"', line):
                    aname, skey = m.group(1), m.group(2)
                    if aname not in atlas_map or skey not in atlas_map[aname]:
                        errors.append(f"{path}:{lineno}: missing sprite key '{skey}' in atlas '{aname}'")
                for m in re.finditer(r'RealV7SpriteCache\.getRect\(\s*"([^"]+)",\s*"([^"]+)"', line):
                    aname, skey = m.group(1), m.group(2)
                    if aname not in atlas_map or skey not in atlas_map[aname]:
                        errors.append(f"{path}:{lineno}: missing sprite key '{skey}' in atlas '{aname}'")

    if errors:
        for e in errors:
            print("  ERROR:", e, file=sys.stderr)
        sys.exit(1)
    print("OK: Cross-module Constants, RemoteNames, ClassicTheme, Roblox Enums, Sprite Keys, and method audit passed with 0 errors.")


def main():
    luau_analyze = ".tools/bin/luau-analyze"
    luau_vm = ".tools/bin/luau"
    out_rbxlx = "workspace_processed/hablox-v1-m3.rbxlx"

    strict_targets = sorted(glob.glob("src/shared/**/*.luau", recursive=True)) + [
        "src/server/Security/Validator.luau",
        "src/server/Security/RateLimiter.luau",
        "src/server/Social/ChatService.luau",
        "src/server/Persistence/RoomConfigStore.luau",
        "src/server/Room/RoomState.luau",
        "src/server/Room/RoomManager.luau",
        "tests/TestHarness.luau",
        "tests/run_tests.luau",
    ]
    run([luau_analyze] + strict_targets, f"1. Official luau-analyze Strict Typecheck ({len(strict_targets)} files)")

    print("=== 2. Luau Syntax Check on All Scripts in src/ ===")
    all_src = sorted(glob.glob("src/**/*.luau", recursive=True))
    for path in all_src:
        res = subprocess.run([luau_analyze, "--mode=nocheck", path], capture_output=True, text=True)
        combined = (res.stdout or "") + (res.stderr or "")
        if "SyntaxError" in combined:
            print(f"SYNTAX ERROR in {path}:\n{combined}", file=sys.stderr)
            sys.exit(1)
    print(f"OK: {len(all_src)} Luau scripts parsed with zero syntax errors.")

    run([luau_vm, "tests/run_tests.luau"], "3. Automated Luau Test Suite (M1 + M2 + M3)")
    run(
        ["python3", "tools/build_rbxlx.py", "default.project.json", out_rbxlx],
        "4. Build Studio-Ready Milestone 3 .rbxlx Place",
    )
    verify_rbxlx_requires(out_rbxlx)
    verify_cross_module_symbols()
    run(
        ["python3", "tools/run_studio_smoke.py", out_rbxlx],
        "7. End-to-End Roblox Studio Server+Client Runtime Smoke Test",
    )
    print("\nALL 7 VERIFICATION GATES PASSED!")


if __name__ == "__main__":
    main()
