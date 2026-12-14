test_that("cached libraries and decoded data are reused and replaced as a pair", {
  base <- require_sif("ARWHEAD")
  cache <- tempfile("cache ")
  withr::local_options(rcutest.cache_dir = cache)
  dir <- withr::local_tempdir()
  file <- file.path(dir, "ARWHEAD.SIF")
  file.copy(file.path(base, "ARWHEAD.SIF"), file)
  evaluate <- function(n = 100L, rebuild = FALSE) {
    with_cutest(
      "ARWHEAD",
      function(p) p$fn(p$x0),
      params = list(N = n),
      sif_dir = dir,
      rebuild = rebuild
    )
  }

  expect_equal(evaluate(), 297)
  entries <- function() list.dirs(cache, recursive = FALSE)
  expect_length(entries(), 1L)
  data <- file.path(entries(), "OUTSDIF.d")
  old <- as.POSIXct("2001-01-01", tz = "UTC")
  Sys.setFileTime(data, old)
  expect_equal(evaluate(), 297)
  expect_equal(as.numeric(file.mtime(data)), as.numeric(old))
  expect_equal(evaluate(rebuild = TRUE), 297)
  expect_true(file.mtime(data) > old)

  unlink(data)
  expect_equal(evaluate(), 297)
  expect_true(file.exists(data))
  writeLines("truncated", data)
  expect_equal(evaluate(), 297)
  expect_gt(file.size(data), 10)
  expect_equal(evaluate(500L), 1497)
  expect_length(entries(), 2L)
  cat("\n", file = file, append = TRUE)
  expect_equal(evaluate(), 297)
  expect_length(entries(), 3L)
})

test_that("failed compilation cannot become a cache hit", {
  require_sif("ARWHEAD")
  cache <- tempfile("cache-")
  withr::local_options(rcutest.cache_dir = cache)
  makevars <- withr::local_tempfile(lines = c("FC = false", "F77 = false"))
  withr::with_envvar(c(R_MAKEVARS_USER = makevars), {
    expect_error(arwhead(), "Fortran compilation")
    expect_length(list.files(cache), 0L)
  })
  expect_equal(
    with_cutest("ARWHEAD", function(p) p$fn(p$x0), list(N = 100)),
    297
  )
})

test_that("caching can be disabled", {
  require_sif("ARWHEAD")
  withr::local_options(rcutest.cache_dir = FALSE)
  expect_equal(
    with_cutest("ARWHEAD", function(p) p$fn(p$x0), list(N = 100)),
    297
  )
  expect_error(cutest_open("ARWHEAD", rebuild = 1), "rebuild")
})
