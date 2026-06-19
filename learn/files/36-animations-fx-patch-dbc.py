#!/usr/bin/env python3
"""
36-animations-fx-patch-dbc.py
------------------------------------------------------------------------------
A tiny, dependency-free helper for *reading* and *cloning* rows in WotLK
(3.3.5a / build 12340) client DBC files - the format behind AnimationData.dbc,
Emotes.dbc, SpellVisual*.dbc, LiquidType.dbc and Light.dbc.

It is intentionally minimal: it parses the WDBC header, lets you dump a row,
and clone-an-existing-row-into-a-new-id (the safe 90% workflow for FX modding -
you almost never invent a row from scratch; you copy a working one and tweak).

USAGE
-----
  # Show the header + first few rows of a DBC (field count, record count):
  python 36-animations-fx-patch-dbc.py info Emotes.dbc

  # Dump one row by its first-column id (usually the id field):
  python 36-animations-fx-patch-dbc.py row Emotes.dbc 5

  # Clone row 5 -> new id 9001 and write a new file (then repack into MPQ):
  python 36-animations-fx-patch-dbc.py clone Emotes.dbc 5 9001 Emotes_new.dbc

NOTE
----
* DBC stores 32-bit fields; strings are offsets into a trailing string block.
* This tool treats every field as a raw uint32 (good enough for clone/inspect).
  For *editing* specific float/colour fields (Light.dbc!), open the file in a
  GUI tool (WDBX Editor) - it knows each DBC's column types. This script is for
  scripted bulk clones and quick inspection in a pipeline.
* WDBC magic = b"WDBC". Header: magic, record_count, field_count,
  record_size, string_block_size (5 x uint32 = 20 bytes).
"""

import struct
import sys

HEADER = struct.Struct("<4sIIII")  # magic, recs, fields, recsize, strsize


def read_dbc(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, recs, fields, recsize, strsize = HEADER.unpack_from(data, 0)
    if magic != b"WDBC":
        raise ValueError(f"{path}: not a WDBC file (magic={magic!r})")
    body_off = HEADER.size
    rows = []
    for i in range(recs):
        off = body_off + i * recsize
        rows.append(list(struct.unpack_from(f"<{fields}I", data, off)))
    str_off = body_off + recs * recsize
    string_block = data[str_off:str_off + strsize]
    return {
        "recs": recs, "fields": fields, "recsize": recsize,
        "strsize": strsize, "rows": rows, "strings": string_block,
    }


def write_dbc(path, dbc):
    recs = len(dbc["rows"])
    fields = dbc["fields"]
    recsize = dbc["recsize"]
    out = bytearray()
    out += HEADER.pack(b"WDBC", recs, fields, recsize, len(dbc["strings"]))
    for row in dbc["rows"]:
        out += struct.pack(f"<{fields}I", *row)
    out += dbc["strings"]
    with open(path, "wb") as f:
        f.write(out)


def cmd_info(path):
    d = read_dbc(path)
    print(f"{path}")
    print(f"  records      : {d['recs']}")
    print(f"  fields/row   : {d['fields']}")
    print(f"  record size  : {d['recsize']} bytes")
    print(f"  string block : {d['strsize']} bytes")
    print("  first 3 rows (raw uint32):")
    for r in d["rows"][:3]:
        print("   ", r)


def cmd_row(path, row_id):
    d = read_dbc(path)
    for r in d["rows"]:
        if r and r[0] == row_id:
            print(f"id {row_id}:", r)
            return
    print(f"id {row_id} not found (col 0). Rows present: {d['recs']}")


def cmd_clone(path, src_id, new_id, out_path):
    d = read_dbc(path)
    src = next((r for r in d["rows"] if r and r[0] == src_id), None)
    if src is None:
        sys.exit(f"source id {src_id} not found")
    if any(r and r[0] == new_id for r in d["rows"]):
        sys.exit(f"new id {new_id} already exists - pick a free id")
    clone = list(src)
    clone[0] = new_id            # overwrite the id column
    d["rows"].append(clone)
    write_dbc(out_path, d)
    print(f"cloned id {src_id} -> {new_id}; wrote {out_path} "
          f"({len(d['rows'])} rows). Repack into patch-W.MPQ next.")


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    cmd, path = sys.argv[1], sys.argv[2]
    if cmd == "info":
        cmd_info(path)
    elif cmd == "row":
        cmd_row(path, int(sys.argv[3]))
    elif cmd == "clone":
        cmd_clone(path, int(sys.argv[3]), int(sys.argv[4]), sys.argv[5])
    else:
        sys.exit(f"unknown command: {cmd}")


if __name__ == "__main__":
    main()
