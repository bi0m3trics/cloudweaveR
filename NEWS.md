# cloudweaveR 0.3.7

- Windows setup defaults to the small ZIP and probes existing GPU runtimes before fetching components. The release builder can also produce offline media.
- Clarified that the released WUI weights use only centered XYZ.

# cloudweaveR 0.3.6

- Forest inference uses batch-16 FP32 crop packing and optimized CUDA neighborhood operations. PTD is the default ground classifier. Both ground methods use lidR. CSF uses the RCSF dependency. Use a fresh preprocessing work directory for this release. The full prepared-cloud cache and separate semantic export are optional.
- Fine-tuning adopts the loaded checkpoint feature schema and checks the prepared training and validation data. See the model training guide for scratch training, continuation and held-out evaluation.
- Prediction, inventory, viewing and pairwise registration support LAS, LAZ, TXT, PTX, point-cloud PLY and PCD. CloudCompare supplies the PTX, PLY and PCD readers.
- Forest inventory can write a native CloudCompare scene with the attributed cloud, breast-height bands, tree IDs and measured DBH labels.
- The Windows deployment includes user guides and a multi-architecture CUDA backend. The source tree contains the package, focused regressions, examples and release tooling.
