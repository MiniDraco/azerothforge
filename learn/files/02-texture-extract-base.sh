#!/usr/bin/env bash
# ==================================================================
#  02-texture-extract-base.sh
#  Bulk-extract textures from the client's base MPQs on Linux/macOS
#  (or WSL) using StormLib's CLI tools, so you can browse/edit them.
#
#  Why:  on a Linux box you usually don't have wow.export's GUI.
#        StormLib (the open-source MPQ library) ships small CLI helpers
#        and there are python bindings (mpyq / stormlib) that read 3.3.5
#        v1 archives just fine.
#
#  PREREQS:
#    - The WoW 3.3.5a Data\ folder (common.MPQ, expansion.MPQ,
#      lichking.MPQ, patch.MPQ, patch-2.MPQ, patch-3.MPQ, locale MPQs).
#    - python3 with the 'mpyq' package:   pip install mpyq
#
#  USAGE:
#    ./02-texture-extract-base.sh  /path/to/WoW/Data  ./extracted  "Creature\\Murloc"
#       arg1 = Data folder
#       arg2 = output folder
#       arg3 = (optional) internal path prefix filter (backslashes)
# ==================================================================
set -euo pipefail

DATA_DIR="${1:?Usage: 02-texture-extract-base.sh <DataDir> <OutDir> [pathPrefix]}"
OUT_DIR="${2:?need output dir}"
PREFIX="${3:-}"

mkdir -p "$OUT_DIR"

# Load order matters: later patches override earlier ones for the SAME
# internal path. We extract in load order so the LAST write wins, which
# matches what the client actually sees.
MPQS=(
  "common.MPQ" "common-2.MPQ"
  "expansion.MPQ" "lichking.MPQ"
  "patch.MPQ" "patch-2.MPQ" "patch-3.MPQ"
)

python3 - "$DATA_DIR" "$OUT_DIR" "$PREFIX" "${MPQS[@]}" <<'PY'
import sys, os
from mpyq import MPQArchive

data_dir, out_dir, prefix = sys.argv[1], sys.argv[2], sys.argv[3]
mpq_names = sys.argv[4:]
prefix = prefix.lower()

for name in mpq_names:
    path = os.path.join(data_dir, name)
    if not os.path.exists(path):
        print(f"  skip (missing): {name}")
        continue
    print(f"  reading {name} ...")
    arc = MPQArchive(path)
    for fname in arc.files or []:
        f = fname.decode("latin-1") if isinstance(fname, bytes) else fname
        if prefix and not f.lower().startswith(prefix):
            continue
        # only pull image-ish assets for this lesson
        if not f.lower().endswith((".blp",)):
            continue
        dest = os.path.join(out_dir, f.replace("\\", os.sep))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "wb") as fh:
            fh.write(arc.read_file(fname))
        print(f"    -> {f}")
print("done. Now convert .blp -> .png with BLPConverter to edit them.")
PY

echo "Extracted under: $OUT_DIR"
