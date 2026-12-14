check_string <- function(x, label) {
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x)) {
    stop(label, " must be a non-empty string", call. = FALSE)
  }
}

sif_directory <- function(sif_dir) {
  if (is.null(sif_dir)) {
    sif_dir <- getOption(
      "rcutest.sif_dir",
      Sys.getenv("RCUTEST_SIF_DIR", Sys.getenv("MASTSIF"))
    )
  }
  check_string(sif_dir, "sif_dir (or RCUTEST_SIF_DIR)")
  if (!dir.exists(sif_dir)) {
    stop("Cannot find SIF directory: ", sif_dir, call. = FALSE)
  }
  normalizePath(sif_dir, mustWork = TRUE)
}

decoder_path <- function() {
  decoder <- getOption(
    "rcutest.sifdecoder",
    Sys.getenv("RCUTEST_SIFDECODER", "sifdecoder")
  )
  check_string(decoder, "sifdecoder path")
  path <- Sys.which(path.expand(decoder))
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
    stop("Cannot find SIF file: ", path, call. = FALSE)
  }
  path
}

run_tool <- function(command, args, dir, step) {
  result <- processx::run(
    command,
    args,
    wd = dir,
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

build_problem <- function(dir, decoder, file, selection) {
  args <- c("-dp", selection$args, file)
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
  sources <- list.files(dir, pattern = "\\.f$")
  if (!length(sources)) {
    stop("Decoder produced no Fortran files", call. = FALSE)
  }
  model <- paste0("model", .Platform$dynlib.ext)
  run_tool(
    file.path(R.home("bin"), "R"),
    c("CMD", "SHLIB", "-o", model, sources),
    dir,
    "Fortran compilation"
  )
  paths <- file.path(dir, c(model, "OUTSDIF.d"))
  if (!isTRUE(all(file.size(paths) > 0))) {
    stop("Missing or empty problem library or OUTSDIF.d", call. = FALSE)
  }
  paths
}
