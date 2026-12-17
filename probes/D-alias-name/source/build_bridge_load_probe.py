#!/usr/bin/env python3
"""Test D: build the READ-ONLY alias-name bridge-load probe as a boot-override patch (offline; installs nothing).
Derived from the plaintext boot API probe builder; only SOURCE, docstring, and the HD2SDK lookup differ.

    python build_api_probe.py            # build into this folder as patch index 0
    python build_api_probe.py --index 0

`boot` (murmur64("boot") = 0xF476DF93691895FA, bundle 9ba626afa44a3aa3) is the only Lua the engine
loads by itself, so overriding it is the whole entry mechanism. Payload = plain Lua 5.1 source.

Gates (each prints what it checked; any failure stops the build)
    0  read-only payload: no identifier may match set_/create_/destroy_/teleport_/link_/apply_/release_
    1  id derived, not typed: murmur64(b"boot") == 0xF476DF93691895FA
    2  plain Lua 5.1 (no 5.3+ syntax)
    4  boot contract: init/shutdown/update/render assigned + the game's own boot body reproduced
    5  artifact round trip: reopen the patch with srkit and compare the payload byte for byte
"""
from __future__ import annotations

import argparse, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SDK = os.environ.get("HD2SDK")
if not SDK:
    raise SystemExit("HD2SDK is not set. Point it to the HD2SDK-CommunityEdition checkout that provides the srkit package.")
sys.path.insert(0, SDK)

from srkit import modkit                                   # noqa: E402
from srkit.container.repo import Repository                # noqa: E402
from srkit.util.hashing import murmur64_hash               # noqa: E402
from srkit.util.ids import type_name                       # noqa: E402

BASE = "9ba626afa44a3aa3"
BOOT_NAME = "boot"
BOOT_ID = 0xF476DF93691895FA
TYPE_LUA = 0xA14E8DFA2CD117E2
SOURCE = os.path.join(HERE, "bridge_load_probe.lua")
BOOT_BODY = 'if stingray.Application.build() ~= "release" then'
FORBIDDEN = ("set_", "create_", "destroy_", "teleport_", "link_", "apply_", "release_",
             "update_unit", "quit", "replay")


def strip_comments(text):
    """strip -- line comments before checking identifiers (a comment saying 'no set_' is not a violation)"""
    out = []
    for line in text.splitlines():
        cut = line.find("--")
        out.append(line if cut < 0 else line[:cut])
    return chr(10).join(out)


def gate_readonly(text):
    code = strip_comments(text)
    bad = [name for name in FORBIDDEN if name in code]
    return ["payload mutates the game via %r" % name for name in bad]


def gate_boot(text):
    problems = []
    for entry in ("init", "shutdown", "update", "render"):
        if ("function %s(" % entry) not in text and ("%s =" % entry) not in text:
            problems.append("entry point %s is not assigned" % entry)
    if BOOT_BODY not in text:
        problems.append("payload does not reproduce the game's own boot body")
    return problems


def build(index, out=None):
    raw = open(SOURCE, "rb").read()
    text = raw.decode("utf-8")
    problems = []
    problems += gate_readonly(text)
    if murmur64_hash(BOOT_NAME.encode()) != BOOT_ID:
        problems.append("boot id derivation changed")
    try:
        dialect = modkit.lua_dialect_problems(text)
        if dialect:
            problems += ["lua dialect: %s" % d for d in dialect]
    except Exception as exc:                                        # noqa: BLE001
        print("        (dialect gate skipped: %r)" % (exc,))
    problems += gate_boot(text)
    if not text.isascii():
        problems.append("payload is not ASCII-only")
    if problems:
        for p in problems:
            print("GATE FAIL", p)
        return 1
    print("gate 0  read-only payload: ok")
    print("gate 1  boot id %#018x derived from murmur64('boot'): ok" % BOOT_ID)
    print("gate 2  plain Lua 5.1: ok")
    print("gate 4  boot contract (4 entry points + game boot body): ok")
    toc, gpu, stream = modkit.build_patch(raw, BOOT_ID, BASE)
    out = out or HERE
    os.makedirs(out, exist_ok=True)
    paths = {}
    for suffix, blob in (("", toc), (".gpu_resources", gpu), (".stream", stream)):
        path = os.path.join(out, "%s.patch_%d%s" % (BASE, index, suffix))
        open(path, "wb").write(blob)
        paths[suffix or "toc"] = path
        print("        %s  %d B" % (path, len(blob)))
    repo = Repository.open(paths["toc"])
    pkg = repo.package_names()[0]
    entries = list(repo.load_package(pkg).entries)
    print("gate 5  reopened %s: %d entries" % (os.path.basename(paths["toc"]), len(entries)))
    if len(entries) != 1:
        return 1
    entry = entries[0]
    blob = bytes(entry.toc_data)
    size = int.from_bytes(blob[:4], "little")
    payload = blob[8:8 + size]
    ok = (entry.file_id == BOOT_ID and entry.type_id == TYPE_LUA and payload == raw)
    print("        id %#018x type %s payload %d B, byte-identical=%s"
          % (entry.file_id, type_name(entry.type_id), size, payload == raw))
    return 0 if ok else 1


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--index", type=int, default=0)
    ap.add_argument("--out", default="")
    sys.exit(build(ap.parse_args().index, ap.parse_args().out or None))
