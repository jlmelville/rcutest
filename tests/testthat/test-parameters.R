test_that("parameters are validated before decoding", {
  require_sif("ARWHEAD")
  expect_error(cutest_open("ARWHEAD", list(100)), "unique")
  duplicate <- stats::setNames(list(100, 100), c("N", "N"))
  expect_error(cutest_open("ARWHEAD", duplicate), "unique")
  expect_error(cutest_open("ARWHEAD", list(n = 100), TRUE), "Unknown")
  expect_error(cutest_open("ARWHEAD", list(N = 10.5), TRUE), "whole")
  expect_error(cutest_open("ARWHEAD", list(N = Inf)), "finite")
  expect_error(cutest_open("ARWHEAD", list(N = 73)), "not listed")
  with_cutest(
    "ARWHEAD",
    function(p) {
      expect_length(p$x0, 73L)
      expect_equal(p$configuration$effective$params$N, 73)
    },
    list(N = 73),
    force = TRUE
  )
})

test_that("real coefficients change the objective at fixed dimension", {
  require_sif("GENHUMPS")
  # The display precision must not round an unlisted decoder setting.
  withr::local_options(list(digits = 3L))
  unlisted <- 1.23456789
  x <- (1:5) / 10
  for (z in c(2, 20, unlisted)) {
    with_cutest(
      "GENHUMPS",
      function(p) {
        a <- x[1:4]
        b <- x[2:5]
        expected <- sum((sin(z * a) * sin(z * b))^2 + 0.05 * (a^2 + b^2))
        expect_equal(p$fn(x), expected, tolerance = 1e-12)
        expect_equal(p$configuration$effective$params$ZETA, z)
      },
      list(N = 5, ZETA = z),
      force = z == unlisted
    )
  }
  expect_error(
    cutest_open("GENHUMPS", list(N = 5, ZETA = 1.23456789012), force = TRUE),
    "Cannot represent ZETA"
  )
})

test_that("a superseded SIF default cannot alias a requested build", {
  base <- require_sif("ARWHEAD")
  dir <- withr::local_tempdir()
  withr::local_options(rcutest.cache_dir = tempfile("defaults-"))
  # Older SIF files can leave two assignments active. Exercise that layout
  # on a private copy without assuming which default the user installed.
  lines <- readLines(file.path(base, "ARWHEAD.SIF"), warn = FALSE)
  rows <- grep("^[ *]IE +N +[0-9]+ +\\$-PARAMETER", lines)
  values <- as.integer(sub("^[ *]IE +N +([0-9]+).*", "\\1", lines[rows]))
  skip_if_not(all(c(100, 500) %in% values), "Need two listed ARWHEAD sizes")
  substr(lines[rows], 1L, 1L) <- ifelse(values %in% c(100, 500), " ", "*")
  writeLines(lines, file.path(dir, "ARWHEAD.SIF"))
  choices <- cutest_parameters("ARWHEAD", dir)
  active <- values[values %in% c(100, 500)]
  expected <- active[2L]
  expect_equal(choices$value[choices$default], expected)

  inspect <- function(params = list()) {
    with_cutest(
      "ARWHEAD",
      function(p) {
        expect_equal(p$configuration$effective$params, list(N = length(p$x0)))
        length(p$x0)
      },
      params = params,
      sif_dir = dir
    )
  }
  expect_equal(inspect(), expected)
  expect_equal(inspect(list(N = active[1L])), active[1L])
  expect_equal(inspect(), expected)
})
