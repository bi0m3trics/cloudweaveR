# Third-party components

cloudweaveR's own source is MIT licensed. Preserve upstream notices when
redistributing sources or compiled deployments.

| Component | Relationship | License and provenance |
|---|---|---|
| Unmodified Arbor 1.1.5, Jean-Romain Roussel | Separate R dependency; public APIs and internal Orbicular fitter through cloudweaveR adapters | GPL >= 3; pinned commit `a2b487f4a23236a42eec50cb6583a5eae15593ed`; matching source shipped in release assets |
| Stock rlas 1.9.5 | Separate LAS reader/writer dependency | GPL-3 with upstream LGPL components; matching source in `upstream/rlas_1.9.5.tar.gz` |
| NVIDIA CUDA runtime | Statically included in the Windows CUDA backend | NVIDIA license; `inst/licenses/NVIDIA-CUDA-EULA.txt`, `inst/NOTICE` |
| R torch / LibTorch / Lantern | Separate runtime dependencies | Their bundled notices and licenses accompany the runtime |
| Other R dependencies | Separate packages in the offline isolated R library | Each installed package retains its DESCRIPTION and license files |

The current release does not patch Arbor or rlas. cloudweaveR's maintained R
adapters are described in `docs/arbor-compatibility.md`. The Windows assets include matching dependency source archives.

Ground classification calls lidR. Its CSF implementation uses the RCSF dependency. Their package license files accompany the Windows dependency library.

Arbor is publicly available at https://github.com/r-lidar/arbor. See
[references](docs/references.md) for attribution and `citation("arbor")` for the
installed software citation. The GPL dependency source archives are release
build prerequisites even though this repository is public; public hosting does
not remove redistribution obligations. Source checkouts and release assets are
different distributions. No training data is included in the repository.
