# Keep real compiler runs isolated from the user's cache.
withr::local_options(
  list(rcutest.cache_dir = tempfile("rcutest-tests-")),
  .local_envir = testthat::teardown_env()
)
