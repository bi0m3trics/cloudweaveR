# Measurement availability is per attribute: a failed QSM volume must not erase
# a directly measured stem. Keep the native estimate in the audit, not volume_m3.
.cw_inventory_quality <- function(audit,min_height,min_dbh) {
  audit$qsm_volume_m3<-audit$volume_m3
  audit$volume_status<-ifelse(audit$qsm_ok & is.finite(audit$volume_m3) & audit$volume_m3>0,
    'native_QSM','unavailable_QSM_flagged')
  audit$volume_m3[audit$volume_status!='native_QSM']<-NA_real_
  audit$exclusion_reason<-vapply(seq_len(nrow(audit)),function(i) {
    r<-character()
    if(!audit$in_aoi[i])r<-c(r,'outside_plot')
    if(audit$edge_tree[i])r<-c(r,'scan_edge')
    if(audit$context_edge[i])r<-c(r,'context_boundary')
    if(audit$small_tree[i]||audit$height_m[i]<min_height)r<-c(r,'below_min_height')
    if(audit$dbh_source[i]!='Orbicular trunk cross-section' || !is.finite(audit$dbh_m[i]) || audit$dbh_m[i]<min_dbh)
      r<-c(r,'dbh_unavailable_or_small')
    if(is.finite(audit$crown_base_m[i]) && (audit$crown_base_m[i]<0 || audit$crown_base_m[i]>audit$height_m[i]))
      r<-c(r,'invalid_crown_base')
    paste(r,collapse=';')
  },character(1))
  audit$included<-!nzchar(audit$exclusion_reason)
  audit
}
