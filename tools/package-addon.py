#!/usr/bin/env python3
"""Package only installable addon files (private smoke builds; no deployment)."""
import argparse
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ADDON = "TuFarmeoForever"


def git(*args: str) -> str:
    return subprocess.check_output(["git", "-C", str(ROOT), *args]).decode("utf-8")


def package(output: Path, stamp_git: bool = False) -> None:
    files = {f"{ADDON}.toc", "README.md"}
    toc_files = set()
    for raw in (ROOT / f"{ADDON}.toc").read_text(encoding="utf-8-sig").splitlines():
        line = raw.strip().replace("\\", "/")
        if not line or line.startswith("#"):
            continue
        path = PurePosixPath(line)
        if path.is_absolute() or ".." in path.parts or path.suffix not in {".lua", ".xml"}:
            raise ValueError(f"Unsupported TOC entry: {line}")
        name = str(path)
        if name in toc_files:
            raise ValueError(f"Duplicate TOC entry: {line}")
        toc_files.add(name)
    files.update(toc_files)
    for folder, formats in (("Data", {".tga", ".blp", ".txt", ".md"}),
                            ("Sounds", {".wav", ".ogg", ".txt", ".md"})):
        files.update(f.relative_to(ROOT).as_posix() for f in (ROOT / folder).rglob("*")
                     if f.is_file() and f.suffix.lower() in formats)
    for name in sorted(toc_files):
        if name.endswith(".lua"):
            for escaped in re.findall(r'["\']((?:Marks|Contours)[/\\]+[^"\']+\.(?:tga|blp))["\']',
                                      (ROOT / name).read_text(encoding="utf-8")):
                relative = "Data/" + re.sub(r"[/\\]+", "/", escaped)
                if relative not in files:
                    raise ValueError(f"Missing map artwork: {relative} (in {name})")
    for name in sorted(files):
        source = ROOT / name
        if not source.is_file() or not source.resolve().is_relative_to(ROOT):
            raise ValueError(f"Invalid addon file: {name}")
    stamp = None
    if stamp_git:
        if git("status", "--porcelain", "--untracked-files=all"):
            raise ValueError("A stamped build requires a clean Git checkout")
        stamp = git("rev-parse", "HEAD").strip()
        if not re.fullmatch(r"[0-9a-f]{40}", stamp):
            raise ValueError("Unexpected Git commit ID")
        if files.difference(git("ls-files", "-z").split("\0")):
            raise ValueError("Stamped ZIP contains files outside the commit")
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for name in sorted(files):
            info = zipfile.ZipInfo(f"{ADDON}/{name}", (1980, 1, 1, 0, 0, 0))
            info.external_attr = (stat.S_IFREG | 0o644) << 16
            contents = (ROOT / name).read_bytes()
            if name == f"{ADDON}.toc" and stamp:
                # Preserve the TOC header and line endings; only the archived bytes change.
                newline = b"\r\n" if b"\r\n" in contents else b"\n"
                first, rest = contents.split(newline, 1)
                contents = newline.join((first, f"## X-Git-Commit: {stamp}".encode("ascii"), rest))
            archive.writestr(info, contents, zipfile.ZIP_DEFLATED, compresslevel=6)
    with zipfile.ZipFile(output) as archive:
        assert archive.testzip() is None
    print(f"{len(files)} files; {output.stat().st_size:,} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="Output ZIP file")
    parser.add_argument("--stamp-git", action="store_true", help="Identify a clean checkout in the ZIP TOC")
    args = parser.parse_args()
    package(args.output, args.stamp_git)
