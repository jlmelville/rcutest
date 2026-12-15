# rcutest

Try out `optim()` or your own optimizer on unconstrained
[CUTEst](https://github.com/ralna/CUTEst) problems with no finite bounds.

## Installation

You'll need R 4.1 or later on macOS or Linux, with C and Fortran compilers.

On **macOS with Homebrew**, install the decoder, CUTEst and the problem
collection from the [CUTEst tap](https://github.com/optimizers/homebrew-cutest).

```sh
brew install optimizers/cutest/sifdecode optimizers/cutest/cutest \
  optimizers/cutest/mastsif
```

<details>
<summary>Linux or a custom CUTEst installation</summary>

The tests passed on Apple silicon and Ubuntu 24.04 (x86-64) with
[CUTEst 2.7.2](https://github.com/ralna/CUTEst/releases/tag/v2.7.2) and
[SIFDecode 3.1.2](https://github.com/ralna/SIFDecode/releases/tag/v3.1.2).
You'll need `include/cutest.h`, the shared library `lib/libcutest_double.so`
(`.dylib` on macOS) with standard integers, the standalone `sifdecoder` and
[SIF files](https://github.com/ralna/SIF). The [Ubuntu CI script](.github/download-cutest.sh)
downloads these for x86-64 Linux with three example problems.

The installer checks `HOMEBREW_PREFIX`, `/usr/local`, `/opt/homebrew` and
`/usr`. At run time, rcutest checks `PATH` for `sifdecoder` and `MASTSIF` for
the SIF directory before trying Homebrew.

For other locations, add the paths to `~/.Renviron` before installing.
If everything is under one directory, just change the first line.

```text
RCUTEST_PREFIX=/path/to/cutest
RCUTEST_SIFDECODER=${RCUTEST_PREFIX}/bin/sifdecoder
RCUTEST_SIF_DIR=${RCUTEST_PREFIX}/sif
```

**Start a fresh R session** so pak's background process sees the changes.
A project's `.Renviron` takes precedence over `~/.Renviron`. If you use
`Sys.setenv()`, set the paths before your first call to pak.

</details>

Only use SIF files you trust. The decoder generates Fortran code that runs in R.

Install rcutest in R with [pak](https://pak.r-lib.org/). If you don't
have pak, run `install.packages("pak")` first.

```r
pak::pak("jlmelville/rcutest")
rcutest::cutest_check(build = TRUE)
```

Look for `TRUE` in the `ok` column and an initial value of 297 for
ARWHEAD. If you don't have `ARWHEAD.SIF`, use `rcutest::cutest_check()` instead.

## Try a problem

How close can `optim()` get to the minimum of zero for the 100-variable
version of ARWHEAD?

```r
library(rcutest)

fit <- with_cutest(
  "ARWHEAD",
  function(p) {
    optim(p$x0, p$fn, p$gr, method = "L-BFGS-B")
  },
  params = list(N = 100L)
)
fit$convergence
fit$value
```

`optim()` returned a convergence code of 0 and a value of about `6e-12`.
How about 5,000 variables? Change `N` to `5000L` and try again.

`with_cutest()` closes the problem when the function returns or signals an
error. Use `cutest_catalog()` to see what's installed and
`cutest_parameters("SROSENBR")` to find out how to set the size of another
problem. See `?with_cutest` for Hessian-vector products and how to keep a
problem open at the console.

## License and acknowledgments

rcutest uses the [MIT License](LICENSE.md). Thanks to Nick Gould, Dominique
Orban and Philippe Toint for [CUTEst](https://github.com/ralna/CUTEst/blob/v2.7.2/LICENSE)
and the [SIF collection](https://github.com/ralna/SIF/blob/6176c34abefa4444c6f4e65c5bfd5d88e4a20d75/LICENSE)
(BSD 3-Clause) and [SIFDecode](https://github.com/ralna/SIFDecode/blob/v3.1.2/LICENSE)
(LGPL 2.1 or later).
