"""Build optional disconnected installation media from verified release files."""
import hashlib
from pathlib import Path
import sys
import tempfile
import zipfile

root, output = map(Path, sys.argv[1:3])
output.mkdir(parents=True, exist_ok=True)
target = output / f"cloudweaveR-{sys.argv[3]}-Windows-Offline.zip"
if target.exists():
    raise SystemExit(f"Archive already exists: {target}")
with tempfile.TemporaryDirectory(dir=output) as staging:
    archive = Path(staging) / target.name
    with zipfile.ZipFile(archive, "x", allowZip64=True) as bundle:
        for path in sorted(root.rglob("*")):
            if path.is_file():
                bundle.write(path, path.relative_to(root))
    with zipfile.ZipFile(archive) as bundle:
        if bundle.testzip() is not None:
            raise ValueError("Offline archive integrity check failed")
    with archive.open("rb") as stream:
        checksum = hashlib.file_digest(stream, "sha256").hexdigest()
    archive.rename(target)
target.with_suffix(".zip.sha256").write_text(f"{checksum}  {target.name}\n")
print(target)
