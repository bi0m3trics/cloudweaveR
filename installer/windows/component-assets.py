"""Build content-addressed release assets from the tested Windows staging payload."""
import argparse
import csv
import hashlib

import os
from pathlib import Path
import shutil

import zipfile

def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()

def table(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf8") as stream:
        writer = csv.writer(stream, delimiter="\t", lineterminator="\n")
        writer.writerow(["component", "asset", "archive_sha", "path", "size", "sha256"])
        writer.writerows(rows)

def pack(component, folder, output, files):
    rows = []
    temp = output / (component + ".tmp")
    with zipfile.ZipFile(temp, "w", allowZip64=True) as archive:
        for path in files:
            relative = path.relative_to(folder).as_posix()
            info = zipfile.ZipInfo(relative)
            info.compress_type = zipfile.ZIP_DEFLATED
            h = hashlib.sha256()
            with path.open("rb") as src, archive.open(info, "w", force_zip64=True) as dest:
                while chunk := src.read(1024 * 1024):
                    h.update(chunk)
                    dest.write(chunk)
            rows.append([relative, path.stat().st_size, h.hexdigest()])
    sha = digest(temp)
    name = component + "-" + sha + ".zip"
    os.replace(temp, output / name)
    return [[component, name, sha, *row] for row in rows]

def main():
    p = argparse.ArgumentParser()
    p.add_argument("payload", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--binary", type=Path)
    p.add_argument("--models-only", action="store_true")
    a = p.parse_args()
    assets = a.out / "assets"
    assets.mkdir(parents=True, exist_ok=True)
    if a.binary:
        sha = digest(a.binary)
        name = a.binary.name
        shutil.copyfile(a.binary, assets / name)
        with zipfile.ZipFile(a.binary) as z:
            rows = [["package", name, sha, i.filename, i.file_size, hashlib.sha256(z.read(i)).hexdigest()]
                    for i in z.infolist() if not i.is_dir()]
        table(a.out / "package.tsv", rows)
        return
    for component, dirname in [("runtime", "torch-runtime"), ("dependencies", "R-library"),
                               ("forest_tls_mls", "models/forest_tls_mls"), ("wui_als", "models/wui_als")]:
        if a.models_only and component in ('runtime','dependencies'):
            continue
        root = a.payload / dirname
        files = sorted(p for p in root.rglob("*") if p.is_file())
        if not files:
            raise ValueError("Empty release component: " + dirname)
        groups, group, size = [], [], 0
        for path in files:
            n = path.stat().st_size
            if group and (size+n > 1500000000 or dirname.startswith("models/")):
                groups.append(group)
                group, size = [], 0
            group.append(path)
            size += n
        groups.append(group)
        rows = []
        for i, group in enumerate(groups):
            rows.extend(pack(component + "-" + str(i+1), root, assets, group))
        table(a.out / (component+".tsv"), rows)
        print(component, len(files), flush=True)

if __name__ == "__main__":
    main()

