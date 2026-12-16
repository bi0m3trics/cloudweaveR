# Reference provenance and licensing

## Models and datasets

- [PointNeXt-S paper](https://arxiv.org/abs/2206.04670) and
  [pinned official source](https://github.com/guochengqian/PointNeXt/tree/b7ec10fd8b9acdb1c3b18e557f0d3465eb919164).
- [PointNeXt](https://doi.org/10.52202/068431-1685).
- [SegmentedForests](https://doi.org/10.1093/forestry/cpaf062).
- [ForestSemantic](https://doi.org/10.1080/10095020.2024.2313325).

Architecture and training modernization were checked against the PointNeXt
paper and pinned source; claims of reference accuracy are not transferred to
this package. The selected upstream configuration is
`cfgs/s3dis/pointnext-s.yaml` plus `default.yaml`.

## Implementation provenance

- Roussel, Jean-Romain. **arbor: Tree Segmentation in MLS/TLS Point Clouds**,
  version 1.1.5. [Public repository](https://github.com/r-lidar/arbor),
  [tested source](https://github.com/r-lidar/arbor/tree/a2b487f4a23236a42eec50cb6583a5eae15593ed).
  A separate GPL (>=3) dependency supplying woody instances, QSM reconstruction,
  passage counts and the native Orbicular cross-section fitter through the
  maintained [cloudweaveR adapters](arbor-compatibility.md). Its temporary passage
  calculation does not replace the exported neural semantic labels.
- [lidR](https://github.com/r-lidar/lidR), [rlas](https://github.com/r-lidar/rlas)
  and [RCSF](https://github.com/r-lidar/RCSF): LAS/LAZ integration, terrain
  classification and cloth-filter dependencies. cloudweaveR's current HAG path
  uses its own TIN interpolation after lidR ground classification.

- [OpenPoints revision db31e0d](https://github.com/guochengqian/openpoints/tree/db31e0d94ede35bc672ef06d1b6e4073a9c269d5):
  model, segmentation, grouping, upsampling, convolution, and PointNet2 batch
  kernels were inspected; they are not executed through Python here.
- [Official R torch extension example](https://github.com/mlverse/lltm): the
  native adapter follows its extension architecture. Kernels and package code
  are original, with no copied PointNet++ CUDA source.

The upstream repositories use MIT licenses, but no claim is made that all
external dependencies share one license. Installed torch/LibTorch licenses
remain applicable; runtime DLLs are not redistributed in the source tarball.

The upstream model configuration is recorded in `reference-config.yaml`.

## Cite the software actually used

```r
citation("cloudweaveR")
citation("arbor")   # tree instances, QSM and measurement workflows
citation("lidR")
citation("rlas")
citation("RCSF")    # when using CSF
```

Record package versions, checkpoint SHA-256, feature schema, class mapping,
`ivf` choice and ground method with reported results. Cite the datasets and
PointNeXt as appropriate. The public source repository does not redistribute
training data or establish unrestricted licenses for external checkpoints.
See [third-party notices](../THIRD_PARTY.md); cloudweaveR's MIT license does not
replace dependency or dataset licenses. No Arbor paper DOI is invented here;
use the installed package's citation and pinned software version.
