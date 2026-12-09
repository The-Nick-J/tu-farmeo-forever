#!/usr/bin/env bash
# Offline smoke test for the exact ZIP, including the real TOC and data.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$here"
lua_bin=${LUA_BIN:-texlua}
python_bin=${PYTHON_BIN:-python3}
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT

for test_file in tests/*.lua; do
    printf '\n>> %s\n' "$test_file"
    "$lua_bin" "$test_file"
done
"$python_bin" tools/package-addon.py "$temp/TuFarmeoForever.zip"
"$python_bin" tools/package-addon.py "$temp/repeat.zip"
cmp "$temp/TuFarmeoForever.zip" "$temp/repeat.zip"
"$python_bin" - "$temp" <<'PY'
import sys
import zipfile
from pathlib import Path, PurePosixPath

root = Path(sys.argv[1])
with zipfile.ZipFile(root / "TuFarmeoForever.zip") as archive:
    names = archive.namelist()
    assert len(names) == len(set(names)) == len({name.casefold() for name in names})
    assert all(not PurePosixPath(n).is_absolute() and ".." not in PurePosixPath(n).parts
               and PurePosixPath(n).parts[0] == "TuFarmeoForever" for n in names)
    assert not any({"tools", "tests", ".git", "SavedVariables"}.intersection(PurePosixPath(n).parts) for n in names)
    assert "TuFarmeoForever/TuFarmeoForever.toc" in names
    for name in ("LICENSE-material-drops.txt", "LICENSE-material-nodes.txt", "Prueba-en-Forever.md"):
        assert f"TuFarmeoForever/Data/{name}" in names
    archive.extractall(root)
PY
lua_path=$(command -v "$lua_bin")
case "$lua_path" in /*) ;; *) lua_path="$here/$lua_path" ;; esac
(
    cd "$temp/TuFarmeoForever"
    "$lua_path" "$here/tests/install.lua" "$here/tests/support/fake-ui.lua"
)
if [[ $# -gt 0 ]]; then
    cp -- "$temp/TuFarmeoForever.zip" "$1"
fi
echo "OK: ZIP reproducible, TOC completo y controles probados sin el cliente de WoW."
