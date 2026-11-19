> Historical 0.3.0 validation. Current 0.3.1 uses unmodified Arbor and stock rlas; see `arbor-compatibility.md` and the final release validation report.

# GitHub handoff validation

Validated locally on 2026-11-18:

- Exported a source-only snapshot using Git's file selection and the repository
  ignore rules. No clouds, model weights, private R libraries, generated native
  binaries or release artifacts were included.
- Installed that snapshot into a new R library without the generated CUDA backend.
- Ran all 55 focused regression expectations successfully, including Arbor
  inventory edge cases, native ground processing and neighbor ordering.
- Downloaded the pinned upstream Arbor commit and applied the checked-in patch
  using the portable R setup helper. Its source preparation and R parsing passed.
- Parsed workflow, issue-template and citation YAML. CI has read-only repository
  permissions. The first hosted GitHub Actions run awaits publication.
- Split the Windows bundle into two assets below 2 GiB, then reconstructed the
  exact original ZIP with PowerShell. The current archive checksum is recorded
  in the release-parts manifest and SHA256SUMS.txt.
- Tested corrupt-part rejection and wrong-final-checksum rejection. Invalid
  reconstructed files were not published by the joiner.

These checks complement the separately tested offline Windows installation and
raw-file inventory described in `arbor-validation.md`. Source CI does not certify
CUDA hardware or replace field assessment of tree measurements.

- LO-03 validation exposed rlas 1.9.5 selecting only nine extra attributes.
  The pinned 1.9.5.9001 integration fixes that and LAS 1.4 progress. A regression
  verifies 15 extra fields and selective exclusion; LO provenance and inventory
  fields also passed a compressed-file round trip. The portable patch helper passed.
