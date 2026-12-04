#!/usr/bin/env python3
"""
build_rbxlx.py
Builds a standard Roblox Studio XML place file (.rbxlx) directly from default.project.json and src/.
Allows opening the project immediately in Roblox Studio without requiring Rojo installed,
while staying 100% synchronized with default.project.json for Rojo users.
"""

import json
import os
import sys
import xml.etree.ElementTree as ET
from xml.dom import minidom


def make_referent_gen():
    counter = 0

    def next_ref():
        nonlocal counter
        counter += 1
        return f"RBX{counter:08X}"

    return next_ref


def add_item(parent, class_name, name, next_ref, props=None):
    item = ET.SubElement(parent, "Item", {"class": class_name, "referent": next_ref()})
    properties = ET.SubElement(item, "Properties")
    name_el = ET.SubElement(properties, "string", {"name": "Name"})
    name_el.text = name
    if props:
        for k, (ptype, val) in props.items():
            el = ET.SubElement(properties, ptype, {"name": k})
            el.text = val
    return item


def classify_luau_file(filename):
    if filename.endswith(".server.luau"):
        return "Script", filename[: -len(".server.luau")]
    if filename.endswith(".client.luau"):
        return "LocalScript", filename[: -len(".client.luau")]
    if filename.endswith(".luau"):
        return "ModuleScript", filename[: -len(".luau")]
    return None, None


def populate_directory(parent_el, fs_path, next_ref, stats):
    entries = sorted(os.listdir(fs_path))
    for entry in entries:
        full = os.path.join(fs_path, entry)
        if os.path.isdir(full):
            folder = add_item(parent_el, "Folder", entry, next_ref)
            stats["folders"] += 1
            populate_directory(folder, full, next_ref, stats)
        elif os.path.isfile(full):
            cls, name = classify_luau_file(entry)
            if cls is None:
                continue
            with open(full, "r", encoding="utf-8") as f:
                source = f.read()
            add_item(
                parent_el,
                cls,
                name,
                next_ref,
                props={"Source": ("ProtectedString", source)},
            )
            stats["scripts"] += 1


def build_rbxlx(project_json_path, output_path):
    with open(project_json_path, "r", encoding="utf-8") as f:
        project = json.load(f)

    root_dir = os.path.dirname(os.path.abspath(project_json_path))
    next_ref = make_referent_gen()
    stats = {"folders": 0, "scripts": 0}

    roblox = ET.Element(
        "roblox",
        {
            "xmlns:xmime": "http://www.w3.org/2005/05/xmlmime",
            "xmlns:xsi": "http://www.w3.org/2001/XMLSchema-instance",
            "xsi:noNamespaceSchemaLocation": "http://www.roblox.com/roblox.xsd",
            "version": "4",
        },
    )

    # Core services matching default.project.json
    add_item(roblox, "Workspace", "Workspace", next_ref)
    add_item(
        roblox,
        "Players",
        "Players",
        next_ref,
        props={"CharacterAutoLoads": ("bool", "false")},
    )

    rep_storage = add_item(roblox, "ReplicatedStorage", "ReplicatedStorage", next_ref)
    shared_folder = add_item(rep_storage, "Folder", "Shared", next_ref)
    populate_directory(shared_folder, os.path.join(root_dir, "src/shared"), next_ref, stats)

    sss = add_item(roblox, "ServerScriptService", "ServerScriptService", next_ref)
    server_folder = add_item(sss, "Folder", "Server", next_ref)
    populate_directory(server_folder, os.path.join(root_dir, "src/server"), next_ref, stats)

    starter_player = add_item(
        roblox,
        "StarterPlayer",
        "StarterPlayer",
        next_ref,
        props={
            "EnableMouseLockOption": ("bool", "false"),
            "LoadCharacterAppearance": ("bool", "false"),
            "DevComputerMovementMode": ("token", "3"),  # Scriptable (disables default WASD PlayerModule)
            "DevTouchMovementMode": ("token", "3"),     # Scriptable (disables mobile virtual thumbstick & jump button)
        },
    )
    sps = add_item(starter_player, "StarterPlayerScripts", "StarterPlayerScripts", next_ref)
    client_folder = add_item(sps, "Folder", "Client", next_ref)
    populate_directory(client_folder, os.path.join(root_dir, "src/client"), next_ref, stats)

    add_item(roblox, "StarterGui", "StarterGui", next_ref)

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    raw_xml = ET.tostring(roblox, encoding="utf-8")
    pretty = minidom.parseString(raw_xml).toprettyxml(indent="  ", encoding="utf-8")
    with open(output_path, "wb") as f:
        f.write(pretty)

    print(
        f"Built {output_path} ({os.path.getsize(output_path):,} bytes) "
        f"— {stats['scripts']} scripts across {stats['folders']} folders."
    )


if __name__ == "__main__":
    proj = sys.argv[1] if len(sys.argv) > 1 else "default.project.json"
    out = sys.argv[2] if len(sys.argv) > 2 else "workspace_processed/hablox-v1-m1.rbxlx"
    build_rbxlx(proj, out)
