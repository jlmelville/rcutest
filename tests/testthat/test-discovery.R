test_that("discovery distinguishes hints, unknowns and compressed input", {
  dir <- tempfile("SIF files ")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  expect_equal(nrow(cutest_catalog(dir)), 0L)
  writeLines("* classification OUR2-AN-V-0", file.path(dir, "FREE.SIF"))
  writeLines("* no metadata", file.path(dir, "UNKNOWN.SIF"))
  file.create(file.path(dir, "BOUND.SIF.gz"))
  writeLines("BOUND   OBR2-AN-V-0", file.path(dir, "CLASSF.DB"))
  catalog <- cutest_catalog(dir)
  expect_identical(catalog$name, c("BOUND", "FREE", "UNKNOWN"))
  expect_identical(catalog$unconstrained, c(FALSE, TRUE, NA))
  expect_identical(catalog$compressed, c(TRUE, FALSE, FALSE))
  expect_error(cutest_open("BOUND", sif_dir = dir), "compressed")
})

test_that("configuration diagnostics report missing paths independently", {
  old <- options(rcutest.sifdecoder = tempfile())
  on.exit(options(old))
  result <- cutest_check(sif_dir = tempfile())
  expect_true(result$ok[result$component == "bridge"])
  expect_false(result$ok[result$component == "sifdecoder"])
  expect_false(result$ok[result$component == "SIF"])
  expect_error(cutest_check(NA), "build")
})

test_that("Homebrew supplies missing paths without overriding user settings", {
  prefix <- withr::local_tempdir()
  sif <- file.path(prefix, "opt", "mastsif", "share", "mastsif")
  bin <- file.path(prefix, "opt", "sifdecode", "bin")
  dir.create(sif, recursive = TRUE)
  dir.create(bin, recursive = TRUE)
  decoder <- file.path(bin, "sifdecoder")
  file.create(decoder)
  Sys.chmod(decoder, "0755")
  writeLines("* classification OUR2-AN-V-0", file.path(sif, "FREE.SIF"))
  withr::local_options(rcutest.sif_dir = NULL, rcutest.sifdecoder = NULL)
  withr::local_envvar(c(
    HOMEBREW_PREFIX = prefix,
    RCUTEST_SIFDECODER = NA,
    RCUTEST_SIF_DIR = NA,
    MASTSIF = NA,
    PATH = "/usr/bin:/bin"
  ))

  expect_identical(cutest_catalog()$name, "FREE")
  check <- cutest_check()
  expect_identical(
    check$detail[check$component == "sifdecoder"],
    normalizePath(decoder)
  )

  withr::local_envvar(c(MASTSIF = prefix, RCUTEST_SIFDECODER = tempfile()))
  expect_equal(nrow(cutest_catalog()), 0L)
  check <- cutest_check()
  expect_false(check$ok[check$component == "sifdecoder"])
})

test_that("a directory override works without a classification database", {
  base <- require_sif("ARWHEAD", "SROSENBR")
  dir <- tempfile("trusted files ")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  files <- c("ARWHEAD.SIF", "SROSENBR.SIF")
  file.copy(file.path(base, files), dir)
  old <- options(rcutest.sif_dir = tempfile())
  on.exit(options(old), add = TRUE)
  expect_identical(cutest_catalog(dir)$file, files)
  choices <- cutest_parameters("SROSENBR", dir)
  expect_true(any(choices$name == "N/2" & choices$value == 25))
  expect_true(all(cutest_check(build = TRUE, sif_dir = dir)$ok))
  expect_error(cutest_catalog(), "Cannot find SIF directory")
})

test_that("unavailable starting vectors cannot silently select the first", {
  require_sif("ARWHEAD")
  expect_error(cutest_open("ARWHEAD", start = 1.5), "start must")
  expect_error(
    cutest_open("ARWHEAD", list(N = 100), start = 2),
    "starting vector 2"
  )
})
