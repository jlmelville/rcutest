# Native checks use the caller's trusted SIF installation. Never download
# or redistribute test problems with the package.
require_sif <- function(...) {
  dir <- Sys.getenv("RCUTEST_SIF_DIR", Sys.getenv("MASTSIF"))
  skip_if(!nzchar(dir), "Set RCUTEST_SIF_DIR for the installed CUTEst tests")
  files <- paste0(c(...), ".SIF")
  skip_if_not(all(file.exists(file.path(dir, files))), "Missing test SIF files")
  dir
}

arwhead <- function() {
  cutest_open("ARWHEAD", params = list(N = 100L))
}
