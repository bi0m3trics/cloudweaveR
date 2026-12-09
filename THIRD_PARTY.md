# Third-party components

cloudweaveR's own source is MIT licensed. Preserve upstream notices when
redistributing sources or compiled deployments.

| Component | Relationship | License and provenance |
|---|---|---|
| Unmodified Arbor 1.1.5 | Separate R dependency; cloudweaveR calls public APIs and the internal Orbicular fitter through its own adapters | GPL >= 3; matching source in the release's `upstream/arbor_1.1.5.tar.gz` |
| Stock rlas 1.9.5 | Separate LAS reader/writer dependency | GPL-3 with upstream LGPL components; matching source in `upstream/rlas_1.9.5.tar.gz` |
| NVIDIA CUDA runtime | Statically included in the Windows CUDA backend | NVIDIA license; `inst/licenses/NVIDIA-CUDA-EULA.txt`, `inst/NOTICE` |
| R torch / LibTorch / Lantern | Separate runtime dependencies | Their bundled notices and licenses accompany the runtime |
| Other R dependencies | Separate packages in the offline private library | Each installed package retains its DESCRIPTION and license files |

The current release does not patch Arbor or rlas. cloudweaveR's maintained R
adapters are described in `docs/arbor-compatibility.md`. The Windows assets include matching dependency source archives.

Ground classification calls lidR. Its CSF implementation uses the RCSF dependency. Their package license files accompany the Windows dependency library.
