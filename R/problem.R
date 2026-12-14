#' Evaluate a local CUTEst problem
#'
#' Use `with_cutest()` to run a function with a problem and automatically
#' release it, including on errors and interrupts. For interactive use,
#' `cutest_open()` keeps the problem available until `cutest_close(p)`.
#' Only one problem can be open in an R process.
#'
#' @param name Exact local problem name without the `.SIF` extension.
#' @param FUN Function taking the open problem as its only argument.
#' @param params Named list of numeric SIF settings. Use exact names such as
#'   `list("N/2" = 25L)` for 50 variables on SROSENBR.
#' @param force Allow unlisted values for known SIF parameters. The problem
#'   definition may impose further restrictions.
#' @param sif_dir Directory of trusted local SIF files. Defaults to option
#'   `rcutest.sif_dir`, then environment variable `RCUTEST_SIF_DIR`, then
#'   `MASTSIF`. Generated code executes in this R process.
#' @param start Starting vector number, from 1 to 3. For alternate starts the
#'   decoder must confirm that the requested vector exists.
#' @param rebuild Recompile even if a matching build is cached. Set the
#'   `rcutest.cache_dir` option to a trusted private directory or `FALSE`
#'   to disable the cache. The default is `RCUTEST_CACHE_DIR` if set, then
#'   `tools::R_user_dir("rcutest", "cache")`.
#' @param p Problem returned by `cutest_open()`.
#'
#' @return `with_cutest()` returns the value of `FUN(p)`. The problem passed to
#'   `FUN` or returned by `cutest_open()` is a list containing
#'   * `x0`, the decoded numeric starting point,
#'   * `fn(par)` and `gr(par)`, the objective and gradient,
#'   * `fg(par)`, a joint evaluation returning a list with `fn` and `gr`,
#'   * `hvp(par, v)`, the Hessian times a direction without forming the matrix,
#'   * `problem`, the decoded name, source path and SHA-256 hash, and
#'   * `configuration`, the requested settings and effective parameters and
#'     dimension.
#'
#'   Supply finite numeric vectors of length `length(p$x0)` for `par` and `v`.
#'   `cutest_close()` returns invisible `NULL`. Closing twice is harmless.
#'   Copies of a problem share its lifetime. After closing, callbacks fail
#'   and ordinary data such as the starting point and results remain usable.
#' @examples
#' \dontrun{
#' fit <- with_cutest("ARWHEAD", function(p) {
#'   stats::optim(p$x0, p$fn, p$gr, method = "L-BFGS-B")
#' }, params = list(N = 100L))
#'
#' p <- cutest_open("SROSENBR", params = list("N/2" = 25L))
#' p$fg(p$x0)
#' cutest_close(p)
#' }
#' @export
with_cutest <- function(
  name,
  FUN,
  params = list(),
  force = FALSE,
  sif_dir = NULL,
  start = 1L,
  rebuild = FALSE
) {
  if (!is.function(FUN)) {
    stop("FUN must be a function", call. = FALSE)
  }
  p <- cutest_open(name, params, force, sif_dir, start, rebuild)
  complete <- FALSE
  on.exit({
    if (complete) cutest_close(p) else try(cutest_close(p), silent = TRUE)
  })
  result <- withVisible(FUN(p))
  complete <- TRUE
  if (result$visible) result$value else invisible(result$value)
}

#' @rdname with_cutest
#' @export
cutest_open <- function(
  name,
  params = list(),
  force = FALSE,
  sif_dir = NULL,
  start = 1L,
  rebuild = FALSE
) {
  handle <- .Call(C_reserve_problem)
  complete <- FALSE
  on.exit(if (!complete) try(.Call(C_end_problem, handle), silent = TRUE))
  if (
    !is.numeric(start) ||
      length(start) != 1L ||
      !is.null(dim(start)) ||
      !(start %in% 1:3)
  ) {
    stop("start must be 1, 2 or 3", call. = FALSE)
  }
  if (!is.logical(rebuild) || length(rebuild) != 1L || is.na(rebuild)) {
    stop("rebuild must be TRUE or FALSE", call. = FALSE)
  }
  path <- sif_path(name, sif_dir)
  decoder <- decoder_path()
  dir <- build_directory()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  file <- basename(path)
  source <- stage_sif(path, dir)
  hash <- sha256(source)
  choices <- parameter_choices(decoder, file, dir)
  selection <- resolve_parameters(choices, params, force)
  entry <- cache_entry(hash, decoder, selection, start)
  files <- problem_files(dir)
  hit <- !rebuild && restore_pair(entry, files)
  if (!hit) {
    build_problem(dir, decoder, file, selection, start)
  }
  data <- .Call(C_start_problem, handle, files[1L], files[2L])
  if (!hit) {
    publish_pair(entry, files)
  }
  n <- length(data[[1L]])
  p <- problem_callbacks(handle, n)
  p$x0 <- data[[1L]]
  p$problem <- list(name = data[[2L]], path = path, sha256 = hash)
  p$configuration <- list(
    requested = list(
      name = name,
      params = params,
      force = force,
      start = start
    ),
    effective = list(
      params = selection$params,
      n = n,
      start = as.integer(start)
    )
  )
  attr(p, "handle") <- handle
  complete <- TRUE
  p
}

#' @rdname with_cutest
#' @export
cutest_close <- function(p) {
  invisible(.Call(C_end_problem, attr(p, "handle", exact = TRUE)))
}

problem_callbacks <- function(handle, n) {
  force(handle)
  force(n)
  vector_arg <- function(x, label) {
    if (
      !is.numeric(x) || !is.null(dim(x)) || length(x) != n || any(!is.finite(x))
    ) {
      stop(
        label,
        " must be a finite numeric vector of length ",
        n,
        call. = FALSE
      )
    }
    as.double(x)
  }
  list(
    fn = function(par) .Call(C_objective, handle, vector_arg(par, "par")),
    gr = function(par) .Call(C_gradient, handle, vector_arg(par, "par")),
    fg = function(par) .Call(C_joint, handle, vector_arg(par, "par")),
    hvp = function(par, v) {
      .Call(C_product, handle, vector_arg(par, "par"), vector_arg(v, "v"))
    }
  )
}
