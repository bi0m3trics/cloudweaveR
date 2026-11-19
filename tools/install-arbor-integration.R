# Compatibility entry point. Since 0.3.1 this installs STOCK Arbor, without patches.
source("tools/install-arbor.R")
install_arbor_integration <- install_arbor_github
if(sys.nframe()==0L)install_arbor_integration()
