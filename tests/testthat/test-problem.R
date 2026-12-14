test_that("one installed bridge switches problems without changing directory", {
  require_sif("ARWHEAD", "SROSENBR")
  wd <- getwd()
  solve_case <- function(name, params, n) {
    with_cutest(
      name,
      function(p) {
        expect_identical(getwd(), wd)
        expect_identical(p$problem$name, name)
        expect_identical(p$configuration$requested$params, params)
        expect_identical(p$configuration$effective$n, n)
        expect_length(p$x0, n)
        expect_match(p$problem$sha256, "^[0-9a-f]{64}$")
        start <- p$fn(p$x0)
        fit <- stats::optim(p$x0, p$fn, p$gr, method = "L-BFGS-B")
        expect_lt(p$fn(fit$par), start)
        list(x = p$x0, value = start, g = p$gr(p$x0))
      },
      params
    )
  }
  first <- solve_case("ARWHEAD", list(N = 100L), 100L)
  expect_equal(first$value, 297)
  expect_equal(max(abs(first$g)), 792)
  second <- solve_case("SROSENBR", list("N/2" = 25L), 50L)
  # Collections differ in the sign of the odd starting coordinates.
  odd <- second$x[seq(1, 50, 2)]
  even <- second$x[seq(2, 50, 2)]
  expected <- sum(100 * (even - odd^2)^2 + (1 - odd)^2)
  expect_equal(second$value, expected)
  expect_identical(solve_case("ARWHEAD", list(N = 100L), 100L), first)
  expect_identical(getwd(), wd)
})

test_that("callbacks and cleanup belong to the exact opening", {
  require_sif("ARWHEAD")
  old <- with_cutest(
    "ARWHEAD",
    function(p) {
      expect_error(arwhead(), "already open")
      expect_equal(p$fn(p$x0), 297)
      p
    },
    list(N = 100L)
  )
  stale <- old$fn
  expect_error(stale(old$x0), "closed")
  p <- arwhead()
  on.exit(cutest_close(p), add = TRUE)
  expect_error(with_cutest("ARWHEAD", identity), "already open")
  expect_error(stale(p$x0), "closed")
  expect_silent(cutest_close(old))
  expect_equal(p$fn(p$x0), 297)
  alias <- p
  cutest_close(alias)
  expect_error(p$gr(p$x0), "closed")
  expect_silent(cutest_close(p))
  expect_error(cutest_close(list()), "cutest_open")
})

test_that("failed acquisition and user errors release the slot", {
  require_sif("ARWHEAD")
  expect_error(cutest_open("NO_SUCH_PROBLEM"), "Cannot find SIF")
  expect_error(
    with_cutest("ARWHEAD", function(p) stop("sentinel"), list(N = 100)),
    "sentinel"
  )
  result <- withVisible(with_cutest(
    "ARWHEAD",
    function(p) {
      value <- p$fn(p$x0)
      cutest_close(p)
      return(invisible(value))
    },
    list(N = 100)
  ))
  expect_false(result$visible)
  expect_equal(result$value, 297)
})

test_that("derivatives agree with independent directional differences", {
  require_sif("ARWHEAD", "SROSENBR")
  check <- function(p) {
    n <- length(p$x0)
    u <- sin(seq_len(n))
    v <- cos(seq_len(n))
    for (x in list(p$x0, p$x0 + u / 10, rep(1L, n), p$x0 - v / 5)) {
      fg <- p$fg(x)
      expect_named(fg, c("fn", "gr"))
      expect_equal(fg$fn, p$fn(x))
      expect_equal(fg$gr, p$gr(x))
      expect_length(fg$gr, n)
      for (d in list(u, v)) {
        h <- 1e-5
        df <- (p$fn(x + h * d) - p$fn(x - h * d)) / (2 * h)
        expect_lt(abs(df - sum(fg$gr * d)), 1e-6 * max(1, abs(df)))
        dg <- (p$gr(x + h * d) - p$gr(x - h * d)) / (2 * h)
        hv <- p$hvp(x, d)
        expect_length(hv, n)
        expect_lt(max(abs(hv - dg)), 1e-6 * max(1, abs(dg)))
      }
    }
    expect_equal(p$hvp(p$x0, rep(1L, n)), p$hvp(p$x0, rep(1, n)))
    expect_error(p$fn(matrix(p$x0)), "par")
    expect_error(p$gr(p$x0[-1]), "length")
    expect_error(p$fg(rep(NA_real_, n)), "finite")
    expect_error(p$hvp(p$x0, 0), "v must")
    expect_error(p$hvp(p$x0, replace(v, n, Inf)), "v must be a finite")
    expect_error(p$hvp(replace(p$x0, 1L, NaN), v), "par must be a finite")
  }
  with_cutest("ARWHEAD", check, list(N = 100))
  with_cutest("SROSENBR", check, list("N/2" = 25))
})
