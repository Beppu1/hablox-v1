#!/usr/bin/env python3
"""
verify_m4.py
Comprehensive 7-Gate Milestone 4 Verification Pipeline for Hablox v1 (1:1 Habbo Hotel v7):
  1. Official luau-analyze strict typecheck across ALL shared, server & test pure-Luau modules
  2. Luau syntax parse check across EVERY script in src/
  3. Full Automated Luau Test Suite (Suites 1-21: M1 + M2 + M3 + M4 + Fuzz + Real V7 Assets)
  4. Build Studio-ready workspace_processed/hablox-v1-real-v7.rbxlx place file
  5. Verify complete Roblox DataModel require() graph in built .rbxlx
  6. Cross-Module Symbol, Roblox Enum, Real V7 Sprite Key & Client Method Static Audit
  7. End-to-End Roblox Studio Server+Client Runtime Smoke Test on Luau 0.748 VM
"""

import glob
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)

LUAU = ".tools/bin/luau"
LUAU_ANALYZE = ".tools/bin/luau-analyze"
PLACE_OUT = "workspace_processed/hablox-v1-real-v7.rbxlx"


def run_step(title, cmd):
    print(f"=== {title} ===")
    p = subprocess.run(cmd, text=True)
    if p.returncode != 0:
        print(f"FAILED: {title} (exit {p.returncode})", file=sys.stderr)
        sys.exit(p.returncode)


def strip_comments(txt):
    txt = re.sub(r"--\[\[.*?\]\]", "", txt, flags=re.S)
    txt = re.sub(r"--[^\n]*", "", txt)
    return txt


def extract_methods(filepath, mod_name):
    txt = strip_comments(open(filepath).read())
    methods = set(re.findall(rf"function\s+{mod_name}[.:]([A-Za-z0-9_]+)\s*\(", txt))
    return methods


def verify_rbxlx_requires(rbxlx_path):
    print(f"=== 5. Verifying Roblox DataModel require() graph in {rbxlx_path} ===")
    tree = ET.parse(rbxlx_path)
    root = tree.getroot()
    parent_map = {}
    children_map = {}
    name_map = {}

    def walk(el, path_parts):
        props = el.find("Properties")
        name = el.attrib.get("class", "")
        if props is not None:
            for p in props:
                if p.attrib.get("name") == "Name":
                    name = p.text or name
        cur_parts = path_parts + [name]
        name_map[el] = (el.attrib.get("class", ""), name, "/".join(cur_parts))
        children_map[el] = {}
        for ch in el:
            if ch.tag == "Item":
                parent_map[ch] = el
                walk(ch, cur_parts)
                children_map[el][name_map[ch][1]] = ch

    for ch in root:
        if ch.tag == "Item":
            walk(ch, [])

    errors = []
    checked = 0
    script_count = 0
    for item, (cls, _name, path) in name_map.items():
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
                cur = next((it for it, (_, _, p) in name_map.items() if p == "ReplicatedStorage/Shared"), None)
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


def run_static_audit():
    print("=== 6. Cross-Module Symbol, Enum, Sprite Key & Client Method Static Audit ===")
    errors = []

    const_txt = strip_comments(open("src/shared/Config/Constants.luau").read())
    const_keys = set(re.findall(r"\b([A-Z][A-Z0-9_]+)\s*=", const_txt))

    pkt_txt = strip_comments(open("src/shared/Net/PacketSchemas.luau").read())
    m_rn = re.search(r"RemoteNames\s*=\s*table\.freeze\(\{(.*?)\}\)", pkt_txt, flags=re.S)
    remote_keys = set(re.findall(r"\b([A-Za-z0-9_]+)\s*=", m_rn.group(1))) if m_rn else set()

    theme_txt = strip_comments(open("src/client/UI/ClassicTheme.luau").read())
    m_tc = re.search(r"Colors\s*=\s*table\.freeze\(\{(.*?)\}\)", theme_txt, flags=re.S)
    theme_colors = set(re.findall(r"\b([A-Za-z0-9_]+)\s*=", m_tc.group(1))) if m_tc else set()
    theme_funcs = (
        set(re.findall(r"function\s+ClassicTheme\.([A-Za-z0-9_]+)\s*\(", theme_txt))
        | set(re.findall(r"ClassicTheme\.([A-Za-z0-9_]+)\s*=", theme_txt))
        | {"Colors"}
    )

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
        "CameraType": {"Fixed", "Attach", "Watch", "Track", "Follow", "Custom", "Scriptable", "Orbital"},
        "SafeAreaCompatibility": {"None", "FullscreenExtension"},
        "ZIndexBehavior": {"Global", "Sibling"},
        "UserInputType": {"Keyboard", "MouseButton1", "MouseButton2", "MouseButton3", "MouseMovement", "MouseWheel", "Touch"},
        "KeyCode": {"Z", "R", "Escape", "Return", "Space", "LeftShift", "RightShift", "Left", "Right", "Up", "Down"},
        "TextChatMessageStatus": {"Success", "Unknown", "Sending", "TextFilterFailed", "Floodchecked", "InvalidPrivacySettings", "InvalidTextChannelPermissions", "MessageTooLong"},
        "TextFilterContext": {"PublicChat", "PrivateChat"},
    }
    for path in sorted(glob.glob("src/**/*.luau", recursive=True)):
        with open(path) as f:
            for lineno, line in enumerate(f, 1):
                for ec, ev in re.findall(r"\bEnum\.([A-Za-z0-9_]+)\.([A-Za-z0-9_]+)", line):
                    if ec not in valid_enums or ev not in valid_enums[ec]:
                        errors.append(f"{path}:{lineno}: invalid Roblox Enum.{ec}.{ev}")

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
    print(f"OK: Cross-module audit passed with 0 errors ({len(remote_keys)} remotes, {sum(len(v) for v in atlas_map.values())} real V7 sprites).")


def main():
    pure_files = sorted(
        glob.glob("src/shared/**/*.luau", recursive=True)
        + [p for p in glob.glob("src/server/**/*.luau", recursive=True) if not p.endswith(".server.luau")]
        + glob.glob("tests/*.luau")
    )
    run_step(f"1. Official luau-analyze Strict Typecheck ({len(pure_files)} files)", [LUAU_ANALYZE] + pure_files)

    all_src = sorted(glob.glob("src/**/*.luau", recursive=True))
    print("=== 2. Luau Syntax Check on All Scripts in src/ ===")
    lines = ["local ok = 0"]
    for p in all_src:
        with open(p, "r", encoding="utf-8") as f:
            src = f.read()
        eq = ""
        while f"]{eq}]" in src or f"[{eq}[" in src:
            eq += "="
        lines.append(f"do local fn, err = loadstring([{eq}[\n{src}]{eq}], {p!r}); assert(fn, err); ok += 1 end")
    lines.append('print("OK: " .. ok .. " Luau scripts parsed with zero syntax errors.")')
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False) as tf:
        tf.write("\n".join(lines))
        tmp_path = tf.name
    try:
        res = subprocess.run([LUAU, tmp_path], text=True)
    finally:
        os.unlink(tmp_path)
    if res.returncode != 0:
        sys.exit(1)

    run_step("3. Automated Luau Test Suite (Suites 1-21: M1-M4 + Fuzz + Real V7 Assets)", [LUAU, "tests/run_tests.luau"])
    run_step(f"4. Build Studio-Ready Milestone 4 .rbxlx Place ({PLACE_OUT})", ["python3", "tools/build_rbxlx.py", "default.project.json", PLACE_OUT])
    verify_rbxlx_requires(PLACE_OUT)
    run_static_audit()
    run_step("7. End-to-End Roblox Studio Server+Client Runtime Smoke Test", ["python3", "tools/run_studio_smoke.py", PLACE_OUT])

    print("\nALL 7 MILESTONE 4 VERIFICATION GATES PASSED!")


if __name__ == "__main__":
    main()
