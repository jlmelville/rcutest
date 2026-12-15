check_string <- function(x, label) {
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x)) {
    stop(label, " must be a non-empty string", call. = FALSE)
  }
}

homebrew_path <- function(...) {
  prefix <- Sys.getenv("HOMEBREW_PREFIX")
  if (!nzchar(prefix)) {
    # R launched outside a shell may not inherit Homebrew's environment.
    if (!startsWith(R.version$os, "darwin")) {
      return("")
    }
    arm <- R.version$arch %in% c("aarch64", "arm64")
    prefix <- if (arm) "/opt/homebrew" else "/usr/local"
  }
  file.path(prefix, "opt", ...)
}

env_path <- function(name) {
  path <- Sys.getenv(name, NA_character_)
  if (!is.na(path)) path
}

sif_directory <- function(sif_dir) {
  if (is.null(sif_dir)) {
    sif_dir <- getOption("rcutest.sif_dir", env_path("RCUTEST_SIF_DIR"))
  }
  if (is.null(sif_dir)) {
    sif_dir <- Sys.getenv(
      "MASTSIF",
      homebrew_path("mastsif", "share", "mastsif")
    )
  }
  check_string(sif_dir, "sif_dir (or RCUTEST_SIF_DIR)")
  if (!dir.exists(sif_dir)) {
    stop("Cannot find SIF directory: ", sif_dir, call. = FALSE)
  }
  normalizePath(sif_dir, mustWork = TRUE)
}

decoder_path <- function() {
  decoder <- getOption("rcutest.sifdecoder", env_path("RCUTEST_SIFDECODER"))
  if (is.null(decoder)) {
    path <- Sys.which("sifdecoder")
    if (!nzchar(path)) {
      path <- Sys.which(homebrew_path("sifdecode", "bin", "sifdecoder"))
    }
  } else {
    check_string(decoder, "sifdecoder path")
    path <- Sys.which(path.expand(decoder))
  }
  if (!nzchar(path)) {
    stop(
      "Cannot run sifdecoder. Set RCUTEST_SIFDECODER to its path.",
      call. = FALSE
    )
  }
  normalizePath(unname(path), mustWork = TRUE)
}

sif_path <- function(name, sif_dir) {
  check_string(name, "name")
  if (!grepl("^[a-zA-Z0-9][a-zA-Z0-9_.+-]*$", name)) {
    stop("Use a problem name without a directory or extension", call. = FALSE)
  }
  path <- file.path(sif_directory(sif_dir), paste0(name, ".SIF"))
  if (!file.exists(path) || dir.exists(path)) {
    if (any(file.exists(paste0(path, c(".gz", ".bz2", ".xz", ".Z"))))) {
      stop("Unpack the compressed SIF file for ", name, call. = FALSE)
    }
    stop("Cannot find SIF file: ", path, call. = FALSE)
  }
  path
}

run_tool <- function(command, args, dir, step) {
  result <- processx::run(
    command,
    args,
    wd = dir,
    env = c("current", TMPDIR = dir),
    stderr_to_stdout = TRUE,
    error_on_status = FALSE
  )
  if (result$status != 0L) {
    stop(
      step,
      " failed (exit ",
      result$status,
      "):\n",
      result$stdout,
      call. = FALSE
    )
  }
  result$stdout
}

build_problem <- function(dir, decoder, file, selection, start) {
  # Without this count the decoder silently substitutes start 1.
  alternate <- if (start != 1L) c("-st", as.character(start), "-o", "1")
  args <- c("-dp", alternate, selection$args, file)
  output <- run_tool(decoder, args, dir, "SIF decoding")
  if (
    !grepl("File successfully decoded", output, fixed = TRUE) ||
      grepl("failed to set|unmatched|skipping", output, ignore.case = TRUE)
  ) {
    stop(
      "Decoder could not apply the requested settings:\n",
      output,
      call. = FALSE
    )
  }
  if (start != 1L) {
    lines <- strsplit(output, "\n", fixed = TRUE)[[1L]]
    header <- grep("nconst.*nstart", lines)[1L]
    counts <- strsplit(trimws(lines[header + 1L]), "[[:space:]]+")[[1L]]
    available <- suppressWarnings(as.integer(counts[4L]))
    if (is.na(available) || available < start) {
      stop(
        "Cannot confirm starting vector ",
        start,
        " for ",
        file,
        call. = FALSE
      )
    }
  }
  sources <- list.files(dir, pattern = "\\.f$")
  if (!length(sources)) {
    stop("Decoder produced no Fortran files", call. = FALSE)
  }
  paths <- problem_files(dir)
  run_tool(
    file.path(R.home("bin"), "R"),
    c("CMD", "SHLIB", "-o", basename(paths[1L]), sources),
    dir,
    "Fortran compilation"
  )
  if (!isTRUE(all(file.size(paths) > 0))) {
    stop("Missing or empty problem library or OUTSDIF.d", call. = FALSE)
  }
  paths
}

build_directory <- function() {
  dir <- tempfile("rcutest-")
  if (!dir.create(dir, mode = "0700")) {
    stop("Cannot create temporary build directory", call. = FALSE)
  }
  dir
}

stage_sif <- function(path, dir) {
  source <- file.path(dir, basename(path))
  if (!file.copy(path, source)) {
    stop("Cannot copy ", path, call. = FALSE)
  }
  source
}
