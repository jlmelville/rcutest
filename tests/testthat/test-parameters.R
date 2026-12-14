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
  x <- (1:5) / 10
  for (z in c(2, 20)) {
    with_cutest(
      "GENHUMPS",
      function(p) {
        a <- x[1:4]
        b <- x[2:5]
        expected <- sum((sin(z * a) * sin(z * b))^2 + 0.05 * (a^2 + b^2))
        expect_equal(p$fn(x), expected)
        expect_equal(p$configuration$effective$params$ZETA, z)
      },
      list(N = 5, ZETA = z)
    )
  }
})
