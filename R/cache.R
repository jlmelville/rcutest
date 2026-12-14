sha256 <- function(path) {
  digest::digest(file = path, algo = "sha256")
}

problem_files <- function(dir) {
  file.path(dir, c(paste0("model", .Platform$dynlib.ext), "OUTSDIF.d"))
}

cache_entry <- function(hash, decoder, selection, start) {
  root <- getOption(
    "rcutest.cache_dir",
    Sys.getenv("RCUTEST_CACHE_DIR", tools::R_user_dir("rcutest", "cache"))
  )
  if (identical(root, FALSE)) {
    return(NULL)
  }
  check_string(root, "rcutest.cache_dir")
  fc <- fortran_compiler()
  compiler <- Sys.which(sub("[[:space:]].*", "", fc))
  makevars <- c(
    file.path(R.home("etc"), "Makeconf"),
    Sys.getenv("R_MAKEVARS_SITE", file.path(R.home("etc"), "Makevars.site")),
    Sys.getenv("R_MAKEVARS_USER", "~/.R/Makevars"),
    paste0("~/.R/Makevars-", R.version$platform)
  )
  # Hash the actual decoder and compiler drivers, including local builds
  # that report the same version. Bump the format if the build recipe changes.
  key <- list(
    format = 2L,
    source = hash,
    # The source contains the defaults. Key overrides by the exact decoder
    # arguments so a request cannot alias an unmodified SIF.
    overrides = selection$args,
    start = as.integer(start),
    platform = R.version$platform,
    r = R.version.string,
    cutest = .Call(C_cutest_version),
    decoder = sha256(decoder),
    fc = fc,
    compiler = sha256(compiler),
    makevars = vapply(makevars[file.exists(makevars)], sha256, character(1)),
    flags = Sys.getenv(c("FCFLAGS", "FFLAGS", "PKG_FFLAGS", "PKG_LIBS"))
  )
  file.path(path.expand(root), digest::digest(key, algo = "sha256"))
}

restore_pair <- function(entry, paths) {
  if (is.null(entry)) {
    return(FALSE)
  }
  src <- file.path(entry, basename(paths))
  manifest <- file.path(entry, "sha256")
  if (!isTRUE(all(file.size(c(src, manifest)) > 0))) {
    return(FALSE)
  }
  # Validate the private copies that will actually be loaded. A truncated
  # OUTSDIF.d can cause a fatal Fortran read error inside CUTEst.
  expected <- readLines(manifest, n = 2L, warn = FALSE)
  if (
    all(file.copy(src, paths)) &&
      identical(
        vapply(paths, sha256, character(1), USE.NAMES = FALSE),
        expected
      )
  ) {
    return(TRUE)
  }
  unlink(paths)
  FALSE
}

publish_pair <- function(entry, paths) {
  if (is.null(entry)) {
    return(invisible(NULL))
  }
  root <- dirname(entry)
  if (!dir.exists(root)) {
    dir.create(root, recursive = TRUE, mode = "0700", showWarnings = FALSE)
  }
  stage <- tempfile(".build-", tmpdir = root)
  if (!dir.create(stage, mode = "0700", showWarnings = FALSE)) {
    stop(
      "Cannot write to ",
      root,
      ". Set options(rcutest.cache_dir = FALSE) ",
      "to disable caching.",
      call. = FALSE
    )
  }
  on.exit(unlink(stage, recursive = TRUE))
  if (!all(file.copy(paths, stage))) {
    stop("Cannot cache the CUTEst library and data", call. = FALSE)
  }
  writeLines(vapply(paths, sha256, character(1)), file.path(stage, "sha256"))
  # Publish a complete directory. Keep the old one until its replacement
  # has been built, opened and staged successfully.
  old <- tempfile(".old-", tmpdir = root)
  if (dir.exists(entry) && !file.rename(entry, old)) {
    stop("Cannot replace CUTEst cache entry", call. = FALSE)
  }
  if (!file.rename(stage, entry)) {
    if (dir.exists(old)) {
      file.rename(old, entry)
    }
    stop("Cannot publish CUTEst cache entry", call. = FALSE)
  }
  unlink(old, recursive = TRUE)
  invisible(NULL)
}
