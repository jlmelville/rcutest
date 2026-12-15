# Native checks use the caller's trusted SIF installation. Never download
# or redistribute test problems with the package.
require_sif <- function(...) {
  dir <- tryCatch(sif_directory(NULL), error = function(e) {
    skip(conditionMessage(e))
  })
  files <- paste0(c(...), ".SIF")
  skip_if_not(all(file.exists(file.path(dir, files))), "Missing test SIF files")
  dir
}

arwhead <- function() {
  cutest_open("ARWHEAD", params = list(N = 100L))
}
