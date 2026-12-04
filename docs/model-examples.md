# Real-data model examples

These are diagnostic visualizations from the released cloudweaverR 0.3.1 native
Windows deployment, generated on November 19, 2026. No training, model edits,
manual relabeling, or image-generation tools were used for these figures.

## Inputs and runs

| Model | Input | Input points | Output points | Processing seconds |
|---|---|---:|---:|---:|
| Forest TLS/MLS | `IFDP_739890_3462330.laz` | 17,381,775 | 14,425,913 | 178.44 |
| WUI ALS | `USGS_LPC_AZ_Coconino_2019_B19_w1414n1474.laz` | 26,146,412 | 26,146,412 | 3713.15 |

Processing includes file I/O, native preprocessing, inference, and export; model
loading is separate. These are observed workflow times on the RTX 5080 development
computer, not a controlled cross-model speed comparison. The two inputs differ
substantially in spatial extent, density, features, and inference contracts.

The forest scan has no embedded CRS; its coordinates were treated as meters,
as required by the forest workflow. Its saved ScanSect-compatible preprocessing
includes filtering, so output point count is lower than input. The WUI tile has
NAD83(2011) / Conus Albers coordinates and NAVD88 heights in meters. Its standard
LAS intensity was explicitly treated as uint16; encoding was not inferred from
the largest observed intensity. The source's 3,651,275 withheld-flagged points
remain in this run. The plots do not silently remove them.

## Export validation

All 26,146,412 WUI points retain their exact XYZ coordinates, order, intensity,
return information, classifications, GPS times, source IDs, and LAS flags.
The stock rlas read/write round trip changes 13,067,344 scan-angle values by
at most one LAS 1.4 storage unit (0.006 degrees). This is recorded separately
in `figures/model-examples/wui-pointwise-validation.json`; scan angles are not
inputs to this model. The export adds only `pred_label`, `pred_conf`, and `hag`.

## Read the figures

- **HAG** is height above the estimated ground surface. The display color scale
  clips below zero and uses a ceiling of the 99.5th percentile for its upper
  limit; underlying output values are unchanged. HAG comes from terrain
  preprocessing and is distinct from the final predicted ground class. Exact HAG quantiles are in the
  summary JSON files.
- **pred_label** is the model's winning semantic class. Each figure has its own
  complete class legend. Counts and percentages use every exported point,
  including classes that are rare or absent. Point shares are not area shares:
  point density, multiple returns, and scan overlap affect these percentages.
- **pred_conf** is winning-class probability, not a calibrated guarantee that
  the label is correct. A score below 0.60 is reported as a descriptive review
  threshold; points are not deleted based on that threshold.
- Forest **foliage_prob** is probability of forest class 4, not a score for
  whether foliage is alive or belongs to a particular tree. WUI has a combined
  vegetation class and no separate foliage-probability output.

These are semantic examples; tree instance reconstruction was not run on these
two files. The forest oblique view uses original XYZ geometry with a local
coordinate origin. The WUI top view shows XY offsets in meters from the tile's
minimum X and Y. All three panels within a figure use the same point sample
(seed 43, at most 350,000 points). They are standard base-R point plots generated
from the prediction files, not AI-generated artwork.

Neither file supplies a verified reference label set matching all model classes.
The diagrams therefore do not establish accuracy, precision/recall, or a
confusion matrix. In the longleaf example, 37.22% of exported points have
confidence below 0.60. In the WUI example the fraction is
96.56%. Review spatial patterns and source quality, including flags,
before using predictions for measurements or decisions. The WUI model's DALES
training does not itself validate its performance on USGS Coconino data.

## Reproduce

Start a fresh R session with the installed Windows deployment. Replace paths
with the original input files available to you:

```r
source("examples/segment-files.R")
segment_laz_files(
  mls_tls = "D:/lidar/IFDP_739890_3462330.laz",
  als = "D:/lidar/USGS_LPC_AZ_Coconino_2019_B19_w1414n1474.laz",
  output_dir = "D:/results/model-examples",
  device = "cuda", threads = 8L,
  forest_batch_size = 16L, als_batch_size = 2L,
  max_points = 40000000, als_intensity_encoding = "uint16"
)
source("examples/render-model-diagnostics.R")
render_model_diagnostics(
  "D:/results/model-examples/forest_tls_mls/IFDP_739890_3462330_semantic.laz",
  "forest_tls_mls", "D:/results/model-examples/figures",
  title = "Forest semantics | Longleaf pine scan")
render_model_diagnostics(
  "D:/results/model-examples/wui_als/USGS_LPC_AZ_Coconino_2019_B19_w1414n1474_semantic.laz",
  "wui_als", "D:/results/model-examples/figures",
  title = "WUI semantics | Coconino, Arizona")
```

The input and output point clouds are not committed to the repository. Original
filenames, source/output/checkpoint SHA-256 hashes, timing definitions, counts,
HAG quantiles, and confidence statistics are in
[`figures/model-examples`](figures/model-examples). Detailed class counts are
CSV files alongside the figures. The rendering helper only needs lidR and
jsonlite from the installed R environment and does not change prediction files.
