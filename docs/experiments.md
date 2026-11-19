> Provenance: this document describes the predecessor pointnextR core and its recorded runs. cloudweaverR reuses that implementation; see package-validation.md for tests of the independent package and LAS interface.

# DALES validation experiments (version0.0.3)

The version0.0.2 checkpoints, converted files, feature LAZs and test predictions remain separate. This workflow does not open the eleven test feature files. The same seed2026 tile split selects23 training and6 validation tiles from the29 official training tiles. K=20 geometric features and all eight predictors are unchanged.

## Matched spatial inputs

The new optional core/context contract uses8m square XY cores and an8m radius cylinder centered on each core. Original-order chunks of at most2048 core points are supervised; uniformly sampled surrounding points fill the4096-point model input. Context points contribute features, but no direct label loss or validation counts. Inputs are shuffled after assembly. XYZ are still centered in double precision before float32 conversion.

Inference uses the same cores, cylinders, point budget and chunk ordering. Input points are spooled to disk by core cell without halos. A new C++ reservoir streams neighboring cell files into a capped16384-point context pool; it never loads a whole dense cell or tile into an R matrix. Empty noncore neighborhoods fall back to a capped reservoir from the core cell. A core can contain arbitrarily many records: its targets are processed in bounded chunks. Metadata grows with occupied cells and disk storage grows with point count, as in the existing streaming backend. The buffer estimate includes the context pool, but excludes the R/torch runtime and model memory.

Only core targets are accumulated. Each point therefore receives one target prediction per spatial vote. spatial_votes>1 resamples context/ordering and averages probabilities before choosing a label. Context overlaps between adjacent cells are not additional target votes. Legacy record-order overlap averaging remains available for checkpoints without a crop contract. New training checkpoints record the point budget and reject mismatched prediction budgets. Prediction restores the caller's R RNG state and restart rejects changed geometry, votes, source or weights.

## Training sampling and augmentation

Three reproducible cached banks provide different crop locations and context samples; banks cycle by epoch. Half the centers are uniform labeled points, half select available classes3through7, then an instance and a point within that class. Instance IDs are sampling metadata only. They never enter features, loss or predictions. Rare classes with very few objects can still repeat; banks do not create new independent examples. Preparation loads one original training tile at a time, guarded at20M points.

Validation has one fixed bank, with the same mixture of uniform and class/instance-stratified centers. Duplicate supervised PointIDs are removed per original tile. This improves rare-class support for comparisons but makes these stratified sampled-core metrics different from the earlier uniform crop metrics and from the full official benchmark. All trials use the exact same validation targets; every class must have positive support before training starts.

The optional rigid_scale augmentation rotates XYZ and normals around Z, applies the same normal sign convention as the native PCA backend, and scales XYZ/HAG together by a sampled factor in[0.9,1.1]. Anisotropy remains unchanged. It does not jitter points or tilt gravity. Legacy TRUE augmentation still means the old generic scale/jitter recipe; the new mode is explicit. Experimental epoch permutations use a separate deterministic seed so augmentation cannot change the minibatch order. Checkpoints include the loss, augmentation, bank policy and dataset fingerprints; sampling changes are rejected on resume.

## Loss and radius options

- ce: existing weighted cross entropy, with configurable smoothing.
- ce_lovasz: CE plus a configurable present-class Lovasz-Softmax term, computed per minibatch after masking ignored targets.
- focal: weighted multiclass focal loss, gamma2 by default; smoothing must be zero. Gamma0 equals weighted CE without smoothing.

Lovasz ordering is computed on detached errors, then differentiable errors are gathered in that order. This avoids an R torch0.17 sorting-index mutation that invalidates SortBackward while retaining the correct piecewise gradient. Independent R loss values and finite differences verify CPU/CUDA gradients. Absent classes are excluded from the Lovasz class mean; all-ignored inputs return differentiable zero.

The DALES fixed-radius baseline remains[3,3,3,3]m. radius_schedule='hierarchical' explicitly selects[0.375,0.75,1.5,3]m. These radii are a hypothesis to test, not a published DALES optimum or a new faithful reference preset. FPS and ball queries are unchanged.

## Screening protocol

Run tools/dales-ablation.R from the package root after installation/native setup. POINTNEXT_DALES_WORK can override the work folder. It creates experiments-v1 and reuses only matching completed crops/checkpoints.

The screening uses32 crops per training tile per bank,64 per validation tile, batch2 and five initial epochs per trial. Every trial starts from seed2026 and the same initial parameter values, with the original100-epoch cosine horizon and the same class weights derived only from training targets. The six fixed-radius trials isolate fixed-versus-cycling banks, smoothing0.2 versus0.05, geometric augmentation, CE+Lovasz, and focal loss. A seventh trial repeats the best fixed-radius recipe with hierarchical radii. The top two are then extended to ten epochs from their latest optimizer/RNG checkpoints. Selection uses validation macro IoU, with macro F1 as a tie-breaker. Epoch, bank, update count and minibatch-order hashes are recorded.

This is an early, single-seed screen. It does not prove convergence or statistical superiority, and it does not guarantee every class improves. The historical five-epoch model is also evaluated on the new validation targets as a descriptive reference; its training budget and crop recipe differ. Earlier reported test scores must not be compared directly to these new validation scores. Do not evaluate or choose settings from test tiles during this process.

Literature motivating the hypotheses: [PointNeXt](https://arxiv.org/abs/2206.04670), [PointNet++](https://arxiv.org/abs/1706.02413), [Lovasz-Softmax](https://arxiv.org/abs/1705.08790), [focal loss](https://openaccess.thecvf.com/content_iccv_2017/html/Lin_Focal_Loss_for_ICCV_2017_paper.html), and [class-balanced learning](https://arxiv.org/abs/1901.05555). Their results on other tasks do not establish gains for this implementation.
