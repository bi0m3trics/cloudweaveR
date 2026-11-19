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

- [OpenPoints revision db31e0d](https://github.com/guochengqian/openpoints/tree/db31e0d94ede35bc672ef06d1b6e4073a9c269d5):
  model, segmentation, grouping, upsampling, convolution, and PointNet2 batch
  kernels were inspected; they are not executed through Python here.
- [Official R torch extension example](https://github.com/mlverse/lltm): the
  native adapter follows its extension architecture. Kernels and package code
  are original, with no copied PointNet++ CUDA source.

The upstream repositories use MIT licenses, but no claim is made that all
external dependencies share one license. Installed torch/LibTorch licenses
remain applicable; runtime DLLs are not redistributed in the source tarball.

reference-config.yaml preserves the selected upstream YAML, including its historical performance comments; those comments are not measurements of this R package. Actual measurements are benchmarks/operations-results.csv and docs/validation.md.

No official precomputed parity fixtures or pretrained weights were imported. Tests use independently constructed contract cases and CPU/CUDA agreement. Full tensor-by-tensor upstream forward/weight parity remains unverified.
