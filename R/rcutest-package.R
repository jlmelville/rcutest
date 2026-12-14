#' @details
#' Start with [cutest_check()] to check your local installation. Use
#' [cutest_catalog()] to find a problem and [cutest_parameters()] to see
#' which settings you can change. Pass the problem to your optimizer inside
#' [with_cutest()].
#'
#' The package requires a separate CUTEst installation with a shared
#' double-precision library and standard integers. Only problems without
#' constraints or finite bounds are supported.
#'
#' @useDynLib rcutest, .registration = TRUE, .fixes = "C_"
#' @keywords internal
"_PACKAGE"
