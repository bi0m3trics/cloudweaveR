# Maintainer handoff for bi0m3trics/cloudweaveR

Repository: https://github.com/bi0m3trics/cloudweaveR (private).
The prepared local checkout is `E:/cloudweaveR`, on its existing `main` branch.
Changes have been left uncommitted. No remote publication is implied by copying
files into this directory. Recipients need repository access, including for
private release downloads.

## Commit and push the source

Review the source and documentation, then commit and push using your Git client
or these commands from the checkout:

```powershell
Set-Location E:/cloudweaveR
git status --short
git add .
git diff --cached --stat
git commit -m "Add cloudweaverR 0.3.1 and Windows deployment documentation"
git push origin main
git tag -a v0.3.1 -m "cloudweaverR 0.3.1"
git push origin v0.3.1
```

Keep `.gitignore`: model weights, clouds, private libraries, compiled runtimes,
and multi-GB release parts must not enter Git history. The source includes R,
C++/CUDA, help, tests, examples, CI, licensing notices, model provenance, Windows
build scripts, and validation reports. Native runtime inference and stock
dependency tests passed locally. Hosted CI has not run for this checkout yet.

## Publish the prepared Windows release

The ignored local directory
`artifacts/releases/0.3.1/github-assets` contains the tested Windows bundle split
into two parts, a SHA-256 joiner and manifest, R binary/source packages, the
source snapshot, upstream Arbor/rlas source, and checksums. These are separate
GitHub Release assets; a Git commit/push alone does not upload them.

The prebuilt package and runtime are the validated 0.3.1 implementation. This
checkout also adds repository URLs and installation/handoff documentation; these
metadata-only additions do not alter the tested runtime. The source snapshot is
regenerated from this checkout before handoff; the packaged R archive retains
the source used for the validated binary build.

After pushing the commit and tag, create a **draft** release in the GitHub web UI
at `v0.3.1`, paste `docs/releases/0.3.1.md`, and upload all files from that assets
directory. Alternatively, with GitHub CLI authenticated to this private repo:

```powershell
$assets = Get-ChildItem -LiteralPath .\artifacts\releases\0.3.1\github-assets -File | Select-Object -ExpandProperty FullName
gh release create v0.3.1 --repo bi0m3trics/cloudweaveR --verify-tag --draft --title "cloudweaverR 0.3.1 for Windows" --notes-file .\docs\releases\0.3.1.md $assets
```

Review/download the draft, verify its parts with `Join-Release.ps1`, then publish
the release. Send collaborators [the Windows guide](install-windows.md).
Do not upload the unsplit 3.24-GB archive as a single release asset. Each supplied
part is under 2 GiB. The source checkout alone cannot run the shipped models.

## Rebuilding later

See `installer/windows/README.md` for rebuilding the installer and payload,
`docs/source-install.md` for source installation, and `docs/windows.md` for the
native compiler/runtime contract. Use `tools/export-github-source.ps1` for clean
source snapshots and `tools/split-release.ps1` for release parts. Regenerate
checksums after changing assets. Preserve matching upstream source archives and
third-party notices. Do not treat historical 0.3.0 patched-dependency notes as
instructions for the current stock-dependency release.
