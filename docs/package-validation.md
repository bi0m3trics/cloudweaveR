# Current validation scope (0.3.1)

Current source tests cover bounded foliage attachment, fixed woody IDs, compact
LAS/LAZ fields with stock rlas, real native Orbicular DBH fitting, independent
diameter/volume quality, and legacy-to-WUI metadata compatibility. Public LAS
integration checks cover HAG export, standard-field preservation, caller
immutability, voxel mapping and cache restarts. Source extra fields beyond the
requested public schema stay in working objects rather than public LAS exports.

The final LO-03 raw-cloud rerun and deployment validation are recorded in the
release's validation files. Earlier measurements below are historical and do
not describe the 0.3.1 output-field contract or current model selection.

## Historical package validation

# cloudweaverR local validation

## Version 0.2.1: offline deployment (2026-11-18)

The Windows package compiled successfully. All 28 native testthat expectations
and the existing LAS/voxel/feature/checkpoint integration tests passed, including
the new `pred_conf` alias and its LAZ roundtrip.

The offline EXE installed into a fresh private directory with development R
libraries, native DLL overrides and development PATH entries removed. Payload
hash verification, pinned dependency checks, native GPU forward/gradient,
point operations, convolution backward and loading both models passed.

The delivered `segment-files.R` then processed raw crops with that installation:

| Input | Raw points | Output points | Processing seconds |
| --- | ---: | ---: | ---: |
| June MLS, 12 m XY crop | 3,532,270 | 2,691,389 | 45.17 |
| DALES ALS, 12 m XY crop | 7,371 | 7,371 | 1.82 |

These times include file read/write, preprocessing and prediction; model loading
is separate. Forest IVF removes points according to the original saved recipe.
Output labels, confidence ranges, forest HAG/foliage probability, class-count
sidecars and timing metadata passed validation. Every original ALS dimension
was preserved, and `pred_conf` exactly matched `pred_conf` after export.
These are deployment smoke tests, not a new accuracy or throughput benchmark.
The release includes the machine-readable record in `validation/validation.json`.

The forest heap optimization was separately checked on all 23,401,089 retained
June points: no changes to native labels, HAG, foliage probability or confidence;
99.9738% agreement with ScanSect. Prediction fell from 1,436.31 to 903.50 seconds
(1.59x faster). This release retains the original float32 model computation.
The full comparison record is in `validation/prediction-speed-comparison.json`.

Local deployment validation used Windows 11 and an RTX 5080. Other computers
must pass the bundled installer's GPU check; compiled GPU targets alone do not
establish validation on those devices. No model was retrained for this release.

## Version 0.1.2: voxel-trained checkpoint contracts

Windows R CMD check passed after adding saved voxel width/origin/feature
contracts, automatic public-API preprocessing and explicit mismatch guards.
The synthetic LAS test saves and reloads such a checkpoint, verifies automatic
prediction matches explicit settings, and rejects conflicting settings.

Preparing the 20 cm DALES run exposed rlas 1.9.5's omission of scalar extra
dimensions beyond the ninth under its default reader. Voxel files contain ten
extras because SourcePointID preserves the original row ordinal, making Nz the
tenth. The uncompressed feature-LAS crop reader now uses the native named-extra
parser with sequential chunks and direct column assignment. The ten-extra
fixture verifies Nz participates in crop features, and the full package check
passed again. No feature data needed regeneration: the missing component was
present in the files. All 7,963,402 target representatives were separately
audited against source XYZ, intensity, semantic/instance labels and original IDs.
Training completion and accuracy are recorded in the separate experiment report,
not inferred from these correctness checks.

## Version 0.1.1: optional voxel prediction (2026-10-22)

Windows Rtools compilation and the full R CMD check passed (Status OK).
The native voxel hash sampler agrees with an independent R reference for
negative/global coordinates, grid boundaries, duplicates, ties, occupancy
and original-row mappings. Invalid inputs are rejected. Synthetic LAS tests
check both feature modes, complete mapping to duplicated original points,
direct/inherited flags, representative IDs, confidence, all original fields,
LAZ roundtrip and restart configuration guards. CPU and RTX 5080 voxel labels
agreed 100%; maximum confidence difference was below 1e-4. The existing CUDA
gradient and nondefault-stream proof also passed. These are correctness tests,
not evidence of trained-model accuracy.

New sampling code is a CPU operation built by Rtools, with no changes to the
MSVC/CUDA kernel DLL or checkpoint weights. Model inference remains on CUDA.
Synthetic uniform points in a 50 m cube were measured at 1 million and
10 million input points at 0.14 m voxel width. See voxel-validation.md for
elapsed time and measured process lifetime peak working set, including
R/runtime/input and output. Input generation was excluded, output/mapping
allocations included; 1,000 points were used for warmup. These are single
exploratory timings rather than repeated stable throughput measurements.
The sampler uses linear auxiliary memory; feature preprocessing and LAS
objects are still in host memory. No whole-cloud class-probability matrix
is introduced. Script: benchmarks/voxel.R.

The frozen epoch-81 DALES checkpoint is compared on 12 windows from six
validation sites in the workspace's dales-work/voxel-validation-v1. The
script validate-cloudweave-voxel.R records the exact source crops and checks
three-vote representative coverage. It compares identical full-resolution
central-core targets and retains full-tile geometric features to isolate
network sampling/propagation effects. This is a sampled validation diagnostic,
not an official full-test benchmark or retrained voxel model. Voxel prediction
remains disabled by default. Another computer/runtime/GPU remains unverified.

## Version 0.1.0

On 2026-10-19, the independent cloudweaverR package installed in a separate Windows R library while the original pointnextR intensity training process continued. The original package/library, training source, GPU DLL and checkpoints were not modified by packaging.

The standard-LAS integration fixture includes every Format 0 field, changing intensity, classification flags, scan angles, source IDs and an extra custom point ID. It starts without any DALES labels or derived predictors. The test computes HAG/PCA features, loads a native nine-channel checkpoint, segments on CPU, writes/reads LAZ, checks every original field and coordinate, verifies the input LAS is unchanged, checks three-vote coverage, verifies restart/input guards and tests a checksum-protected model bundle.

The same public LAS API ran on the RTX 5080. Maximum difference between CPU and CUDA averaged class probabilities was **3.973643e-7**; label agreement was **100%**. The CUDA forward, gradient and nondefault-stream proof passed. This is a synthetic correctness test with an untrained small-width model, not an accuracy or large-cloud performance benchmark.

A nonconstant compact R sequence exposed an rlas 1.9.5 writer issue: ALTREP columns could be collapsed to their first value. The package now materializes these columns through a small native helper before writing or returning segmented LAS data. The fixture explicitly checks the full custom-ID sequence and all standard fields after compression. The only remaining integration-test warning is the installed torch binary's R patch-version warning (built under R 4.6.1, run on R 4.6.0).

Hardware/runtime: Windows 11 x64, Intel i7-14700F, RTX 5080 16 GB sm_120, driver 616.92; R 4.6.0, torch 0.17.0, LibTorch 2.8.0+cu128. Rtools45 builds the R-facing DLL; the existing kernel binary was compiled with MSVC 19.44 and CUDA toolkit 13.3. The package includes the corresponding C++/CUDA source and build instructions.

Earlier architecture/native/training/DALES measurements in the other documentation belong to the predecessor pointnextR implementation. They are provenance for the reused core, not new cloudweaverR measurements. New test and build logs reside outside the package source tree in the workspace. A second computer and other GPU/runtime stacks remain unverified. The final 100-epoch intensity checkpoint is supplied separately when the training/export job completes. Registration is not implemented and this package is not production-qualified.
