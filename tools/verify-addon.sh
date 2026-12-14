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
package_args=()
stamp=""
if git rev-parse --verify HEAD >/dev/null 2>&1 && [[ -z "$(git status --porcelain --untracked-files=all)" ]]; then
    stamp=$(git rev-parse HEAD)
    package_args+=(--stamp-git)
fi
"$python_bin" tools/package-addon.py "$temp/TuFarmeoForever.zip" "${package_args[@]}"
"$python_bin" tools/package-addon.py "$temp/repeat.zip" "${package_args[@]}"
cmp "$temp/TuFarmeoForever.zip" "$temp/repeat.zip"
"$python_bin" - "$temp" "$stamp" <<'PY'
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
    toc = archive.read("TuFarmeoForever/TuFarmeoForever.toc").decode("utf-8-sig")
    stamps = [line for line in toc.splitlines() if line.startswith("## X-Git-Commit:")]
    assert stamps == ([f"## X-Git-Commit: {sys.argv[2]}"] if sys.argv[2] else [])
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
