#' Discover local CUTEst problems and parameters
#'
#' `cutest_catalog()` lists local SIF files without compiling them.
#' `cutest_parameters()` asks the decoder which settings a file offers.
#' Use these names and values in the `params` argument to [with_cutest()].
#'
#' The catalogue reads classifications from `CLASSF.DB` when available, then
#' checks the headers of uncompressed files for missing entries. A `U` in
#' the second position suggests an unconstrained problem. Opening the
#' problem checks for constraints and finite bounds.
#'
#' @inheritParams with_cutest
#' @return `cutest_catalog()` returns a data frame with one row per file.
#'   Use `name` to open the problem and `file` to locate it in `sif_dir`.
#'   Both `classification` and the logical `unconstrained` flag are `NA` for
#'   unknown classifications. Unpack files marked `compressed` before use.
#'
#'   `cutest_parameters()` returns a data frame with one row per listed
#'   choice and zero rows if there are no parameters. Each row gives the
#'   parameter `name`, numeric `value`, the decoder's spelling of that value
#'   (`literal`) and logical flags for integer parameters (`integer`) and
#'   default values (`default`). If a parameter has several active assignments,
#'   the last one supplies the default.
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
#' Once rcutest loads, use this to find out whether R can locate the decoder,
#' the Fortran compiler configured for R and your problem files. Set
#' `build = TRUE` to test the whole process from decoding to evaluation.
#'
#' To select a decoder, set the `rcutest.sifdecoder` option or the
#' `RCUTEST_SIFDECODER` environment variable, in that order of precedence.
#' Otherwise rcutest looks for `sifdecoder` on your search path, then in
#' Homebrew's `sifdecode` installation.
#'
#' To find the decoder and SIF files, rcutest uses `HOMEBREW_PREFIX` if set.
#' On macOS it otherwise checks the default Homebrew location for your R
#' architecture. This works even when R starts outside a terminal.
#'
#' @inheritParams with_cutest
#' @param build If `TRUE`, compile and evaluate ARWHEAD with 100 variables.
#'   This requires `ARWHEAD.SIF` in the selected directory. Close any open
#'   problem first.
#' @return A data frame with one row per `component`. When `ok` is `FALSE`,
#'   `detail` gives the error message. Otherwise it reports the CUTEst header
#'   version, the resolved paths or the result of the optional evaluation.
#'   The usual starting point for ARWHEAD with 100 variables gives 297.
#' @seealso [cutest_catalog()], [with_cutest()]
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
