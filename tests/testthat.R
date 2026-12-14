library(testthat)
library(rcutest)

results <- test_check("rcutest")
if (
  Sys.getenv("RCUTEST_REQUIRE_TESTS") == "true" &&
    any(as.data.frame(results)$skipped)
) {
  stop("The configured CUTEst test suite must run without skips.")
}
