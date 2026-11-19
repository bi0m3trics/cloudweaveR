#pragma once
// Avoid symbol collisions with an independently loaded RCSF shared library.
#define CSF cloudweaver_CSF117
#define Cloth cloudweaver_Cloth117
#define Particle cloudweaver_Particle117
#define Constraint cloudweaver_Constraint117
#define Rasterization cloudweaver_Rasterization117
#define c2cdist cloudweaver_c2cdist117
#define Vec3 cloudweaver_Vec3117
#define csf cloudweaver_csf117
#define read_xyz cloudweaver_read_xyz117
// Match the installed ScanSect wheel, which enables OpenMP. The bridge pins
// its worker count explicitly so R/torch cannot silently change this contract.
#define CSF_USE_OPENMP
