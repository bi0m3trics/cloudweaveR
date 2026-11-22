# Third-party components

cloudweaverR's own source is MIT licensed. Preserve upstream notices when
redistributing sources or compiled deployments.

| Component | Relationship | License and provenance |
|---|---|---|
| Cloth Simulation Filter 1.1.7 | `src/csf_vendor_*`, native terrain preprocessing | Apache-2.0; `inst/licenses/CSF-1.1.7/LICENSE.txt` and source notices |
| Unmodified Arbor 1.1.5 | Separate R dependency; CloudWeaver calls public APIs and the internal Orbicular fitter through its own adapters | GPL >= 3; matching source in the release's `upstream/arbor_1.1.5.tar.gz` |
| Stock rlas 1.9.5 | Separate LAS reader/writer dependency | GPL-3 with upstream LGPL components; matching source in `upstream/rlas_1.9.5.tar.gz` |
| NVIDIA CUDA runtime | Statically included in the Windows CUDA backend | NVIDIA license; `inst/licenses/NVIDIA-CUDA-EULA.txt`, `inst/NOTICE` |
| R torch / LibTorch / Lantern | Separate runtime dependencies | Their bundled notices and licenses accompany the runtime |
| Other R dependencies | Separate packages in the offline private library | Each installed package retains its DESCRIPTION and license files |

The current release does not patch Arbor or rlas. CloudWeaver's maintained R
adapters are described in `docs/arbor-compatibility.md`. Historical integration
patches under `tools/` document version 0.3.0 and are not applied by current
installation or deployment scripts. `tools/install-arbor.R` installs the pinned,
unmodified upstream commit. The offline release includes matching source archives
for its Arbor and rlas binaries.

Model provenance is recorded in `docs/model-cards.md`. Source licensing does not
replace the terms applicable to upstream datasets or third-party runtimes.

## Registration

Pairwise registration uses the package C++ spatial index, covariance normals, and native R LAS I/O. The stage design follows ScanSect and the [HDMapping registration workflow](https://github.com/MapsHD/HDMapping).
