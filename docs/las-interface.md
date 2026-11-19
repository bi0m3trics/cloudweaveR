# Standard LAS interface and model contract

`cloudweaver_segment(las, model)` takes a `lidR::LAS` read from `.las` or `.laz` and returns a LAS with `pred_label`, `pred_conf`, and `hag`. Forest output also contains `foliage_prob`. Public exports use these names only; legacy `pred_confidence` is accepted on compatible inputs but is not exported. `cloudweaver_predict_file()` wraps reading, segmentation and output writing. A model is loaded once with `cloudweaver_load_model()` and reused.

For release 0.3.1, use `segment-files.R` and the models described in [the deployment guide](transfer.md). The forest ScanSect route uses its saved native IVF, CSF/TIN HAG, 4 cm sampling, exact KNN crops and mean voting; it retains `hag` and `foliage_prob`. IVF can remove points, and its output Classification contains the native ground classification. The generic ALS route described below preserves the original Classification. Neither route writes semantic codes into Classification.

## Standard Point Data Record Format 0

The input needs standard X, Y, Z and unsigned-short Intensity. Other standard fields are carried through unchanged: ReturnNumber, NumberOfReturns, ScanDirectionFlag, EdgeOfFlightline, Classification, ScanAngleRank, UserData and PointSourceID. Working R objects may retain source extra dimensions. Public LAS/LAZ files retain only the requested semantic extra fields, plus `treeID` for inventory. These fields are not confused with semantic ground truth or the model output. In particular, PointSourceID is not a unique point identifier; prediction uses original row ordinals to map results back exactly.

No SemClass, InsClass, PointID, RawIntensity, HAG or normals need be present. The working feature copy receives `RawIntensity=Intensity`, ground classification, HAG, anisotropy and normals. Original Classification is preserved in the returned LAS. The caller's data.table is copied before preprocessing so it cannot be mutated by reference.

Eight-channel legacy checkpoints use XYZ/HAG/anisotropy/normals; the intensity model adds original standard Intensity divided by 65535. Predictor names, normalization, classes, terrain parameters and the crop contract come from the checkpoint. Semantic and instance labels never enter the features. Integer class codes in 0..255 are required for the unsigned-byte `pred_label` field.

Coordinates must be meters. Known geographic CRSs and nonmetric projected units are rejected. With no CRS, the caller is responsible for supplying local metric coordinates; a CRS is never inferred or assigned. Original coordinate values and storage metadata are retained when adding labels.

## Legacy intensity-model geometry

The following describes the older intensity checkpoint. The current WUI ALS
release uses the saved eigen13 contract; its manifest is authoritative for
features, preprocessing and crop sizes. Do not substitute legacy settings.

### Shared feature and crop geometry

The legacy intensity model uses CSF ground classification, the lowest estimated ground point per 1 m grid cell, a 0.5 m TIN terrain raster, and `lidR::height_above_ground()`. Anisotropy and normals share one native k=20 KD-tree/eigensystem. Exact parameters are read from the checkpoint rather than independently chosen for inference.

The crop contract specifies the same 8 m square core, 8 m context cylinder, 4096 total input points, at most 2048 supervised core targets and bounded 16384-point context pool as training. The network keeps its fixed 3 m ball-query radii. Training cycles three spatial crop banks; inference covers every core and varies context/order three times. Class probabilities are averaged, not integer labels. XYZ are centered in double precision before float32 tensor creation.

## Memory, restart and output

The public LAS object and feature preprocessing occupy memory proportional to one cloud, and the output needs a single integer label per point. `max_points=2e7` guards preprocessing. The prediction engine spools spatial cells and probabilities to disk in bounded chunks; no N-by-class in-memory probability matrix is allocated. `memory_budget_mb` covers an estimate of inference buffers, not R/torch, the LAS objects or terrain preprocessing. Larger acquisitions must be partitioned with spatial buffers before using the object interface. A catalog-wide streamed feature pipeline is not implemented.

Use a persistent exclusive `work_dir` for restart. Source attributes/header, model weights, feature software versions and prediction geometry are checked; changed inputs/settings are rejected. Existing output paths and existing pred_label fields are rejected so replacement is deliberate. A completed work directory contains prediction sidecars and las-complete.rds provenance. The final LAS/LAZ is written to a temporary file and renamed on success.

This entry point performs semantic segmentation. Use `cloudweaver_inventory_file()` for Arbor wood instances, connected foliage, and tree measurements; registration is outside this workflow. A DALES-trained model may not generalize to different sensors, intensity calibration, densities or semantic definitions; transferable code/checkpoints are not evidence of cross-domain accuracy.

Optional `voxel_size=0.14` predicts representatives and restores labels to every original row. See [voxel sampling](voxel-prediction.md) for grid contracts, inherited confidence, extra dimensions and feature modes. It is disabled by default because the supplied checkpoint was trained on raw clouds.
