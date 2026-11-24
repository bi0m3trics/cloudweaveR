# Publishing the incremental Windows release

Build with `installer/windows/build-installer.ps1`. Publish the small setup ZIP
and **every file** in the resulting windows/assets directory to the tag in
release.dcf. These include content-addressed component archives, the R package
source and corresponding upstream sources. Keep earlier tags accessible.
For offline distribution, keep the component files beside Setup in assets/.
