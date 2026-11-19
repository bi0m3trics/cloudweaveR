library(cloudweaverR)
pointnext_native_load();print(pointnext_backend_info());print(pointnext_proof('cpu'))
if(torch::cuda_is_available())print(pointnext_proof('cuda'))
for(test in c('augmentation','crop-cache','dales-check','dales-model','loss','experimental-loss','metrics','ops-check','model-check','training-check','bank-resume','stream-check','spatial-crops'))source(file.path('tests',paste0(test,'.R')))
