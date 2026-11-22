# Buffered XYZ inference for WUI ALS

CloudWeaver selects buffered inference when a WUI checkpoint has the XYZ-only
feature schema and the 50-meter block and 15-centimeter voxel experiment metadata.
Use the normal `cloudweaver_load_model()` and `segment_lidar()` entry points.

The inference grid starts at the input point cloud's minimum X and Y. Each
50-meter core reserves up to 6,144 representatives. Points from the surrounding
5-meter buffer fill the remaining capacity up to 8,192 total representatives.
Coordinates are centered before conversion to the model's float32 tensors.
Each original point receives the class and confidence of its nearest core
representative. Context points are emitted only by their own core. The LAS/LAZ
writer retains the original point order and attributes and adds `pred_label`
and `pred_conf`.

The R implementation uses a deterministic R sampler. Representative order and
random draws can differ from the NumPy experiment. A single input file provides
context for internal block boundaries. Buffering across file boundaries
requires a larger input that includes neighboring points.

Epoch 99 was selected by validation mIoU from the completed 500-epoch DALES run. Full-resolution evaluation across all 11 official test tiles yielded 62.73% mean IoU and 95.33% overall accuracy.
