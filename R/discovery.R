#' Discover local CUTEst problems and parameters
#'
#' `cutest_catalog()` lists local SIF files without compiling them. The second
#' character of a CUTEst classification is `U` for an unconstrained problem.
#' This is a hint. Opening a problem checks the decoded constraints and bounds.
#' `cutest_parameters()` runs the decoder's `-show` command for one file.
#'
#' @inheritParams with_cutest
#' @return `cutest_catalog()` returns a data frame with the problem `name`,
#'   `file`, `classification`, logical `unconstrained` hint and `compressed`
#'   flag. Missing classification information gives `NA`. Unpack compressed
#'   files before opening them. `cutest_parameters()` returns one row for each
#'   listed choice, with parameter `name`, numeric `value`, decoder `literal`
#'   and logical `integer` and `default` flags. If a file assigns a parameter
#'   more than once, the last active assignment is marked as the default.
#' @examples
#' \dontrun{
#' catalog <- cutest_catalog()
#' subset(catalog, unconstrained & !compressed)
#' cutest_parameters("SROSENBR")
#' }
#' @export
cutest_catalog <- function(sif_dir = NULL) {
  dir <- sif_directory(sif_dir)
  pattern <- "\\.SIF(\\.(gz|bz2|xz|Z))?$"
  files <- list.files(dir, pattern = pattern)
  names <- sub(pattern, "", files)
  compressed <- !endsWith(files, ".SIF")
  classification <- rep(NA_character_, length(files))
  db <- file.path(dir, "CLASSF.DB")
  if (file.exists(db)) {
    records <- trimws(readLines(db, warn = FALSE))
    fields <- strsplit(records, "[[:space:]]+")
    ids <- vapply(fields, `[`, character(1), 1L)
    codes <- vapply(fields, `[`, character(1), 2L)
    classification <- codes[match(names, ids)]
  }
  inspect <- which(!compressed & is.na(classification))
  for (i in inspect) {
    header <- readLines(file.path(dir, files[i]), n = 100L, warn = FALSE)
    label <- "^\\*[[:space:]]*classification[[:space:]]+"
    line <- grep(label, header, value = TRUE, ignore.case = TRUE)[1L]
    code <- sub(label, "", line, ignore.case = TRUE)
    classification[i] <- sub("[[:space:]].*", "", code)
  }
  classification[
    !grepl("^[A-Z][A-Z][A-Z][0-9]-", classification)
  ] <- NA_character_
  data.frame(
    name = names,
    file = files,
    classification = classification,
    unconstrained = substr(classification, 2L, 2L) == "U",
    compressed = compressed
  )
}

#' @rdname cutest_catalog
#' @export
cutest_parameters <- function(name, sif_dir = NULL) {
  path <- sif_path(name, sif_dir)
  dir <- build_directory()
  on.exit(unlink(dir, recursive = TRUE))
  stage_sif(path, dir)
  parameter_choices(decoder_path(), basename(path), dir)
}

#' Check a local CUTEst installation
#'
#' The package must already be linked to a working CUTEst shared library.
#' Check the decoder, R's configured Fortran compiler and the SIF directory.
#' Set `RCUTEST_SIFDECODER` or the `rcutest.sifdecoder` option to override
#' the `sifdecoder` executable on the search path.
#'
#' @inheritParams with_cutest
#' @param build If `TRUE`, also compile and evaluate the trusted local ARWHEAD
#'   problem with 100 variables. This requires the problem file and an unused
#'   CUTEst session.
#' @return A data frame with `component`, logical `ok` and `detail` columns.
#' @examples
#' cutest_check()
#' @export
cutest_check <- function(build = FALSE, sif_dir = NULL) {
  if (!is.logical(build) || length(build) != 1L || is.na(build)) {
    stop("build must be TRUE or FALSE", call. = FALSE)
  }
  check <- function(component, expr) {
    tryCatch(
      data.frame(component, ok = TRUE, detail = unname(expr)),
      error = function(e) {
        data.frame(component, ok = FALSE, detail = conditionMessage(e))
      }
    )
  }
  result <- rbind(
    check("bridge", paste("CUTEst", .Call(C_cutest_version))),
    check("sifdecoder", decoder_path()),
    check("Fortran", fortran_compiler()),
    check("SIF", sif_directory(sif_dir))
  )
  if (build) {
    smoke <- check(
      "ARWHEAD",
      with_cutest(
        "ARWHEAD",
        function(p) {
          sprintf("n = %d, initial value = %g", length(p$x0), p$fn(p$x0))
        },
        params = list(N = 100L),
        sif_dir = sif_dir,
        rebuild = TRUE
      )
    )
    result <- rbind(result, smoke)
  }
  result
}

fortran_compiler <- function() {
  fc <- run_tool(
    file.path(R.home("bin"), "R"),
    c("CMD", "config", "FC"),
    tempdir(),
    "R CMD config FC"
  )
  program <- sub("[[:space:]].*", "", trimws(fc))
  if (!nzchar(Sys.which(program))) {
    stop("Cannot find the Fortran compiler configured by R: ", program)
  }
  trimws(fc)
}
