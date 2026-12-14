# rcutest

How well does your optimizer do on a problem with 100 variables? How about
5,000? [CUTEst](https://github.com/ralna/CUTEst) has a collection of test
problems, many of which let you choose the number of variables. With
**rcutest** you can try them out in R using `optim()` or your own optimizer.

The package handles unconstrained problems with no finite bounds. It uses
the double-precision CUTEst library with standard integers.

## Try a problem

Suppose you've [installed rcutest](#installation) and have a copy of
`ARWHEAD.SIF`. Let's minimize the 100-variable version with L-BFGS-B.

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

`p` supplies the starting point, objective function and gradient in the form
`optim()` expects. The objective starts at 297. In the run used for this
example, `optim()` returned a convergence code of 0 and a value of about
`6e-12`.

`with_cutest()` returns whatever your function returns and closes the problem
even if there's an error. You can keep the fit, but you can only call
`p$fn` and `p$gr` while the problem is open. To compare two optimizers on
the same starting point, run both inside the function. For example, if you
have **mize** installed, you can pass it the whole problem with
`mize::mize(p$x0, p, method = "L-BFGS")`.

## How many variables?

```r
head(cutest_catalog())
cutest_parameters("SROSENBR")
```

It's tempting to pass `N = 50` for a 50-variable problem. But SROSENBR is
made up of pairs of variables, and the parameter in its file is called
`N/2`. So we want 25 pairs. Let's open it at the console and take a look.

```r
p <- cutest_open("SROSENBR", params = list("N/2" = 25L))
length(p$x0)
fg <- p$fg(p$x0)
fg$fn
head(fg$gr)
cutest_close(p)
```

`p$fg()` evaluates the objective and gradient together. If your optimizer
uses Hessian-vector products, `p$hvp(x, v)` computes one without forming the
Hessian. Only one problem can be open per R process. Close it before opening
another. See `?with_cutest` for alternate starting points, unlisted parameter
values and how to reuse compiled problems.

## Installation

On macOS or Linux, you'll need R 4.1 or later with C and Fortran compilers.
Check which Fortran compiler R expects with `R CMD config FC`. You'll also
need three parts of the CUTEst distribution.

- The [CUTEst headers and shared library](https://github.com/ralna/CUTEst/releases/tag/v2.7.2)
  under the same prefix, for example `include/cutest.h` and
  `lib/libcutest_double.so` (`.dylib` on macOS).
- The standalone [SIFDecode](https://github.com/ralna/SIFDecode/releases/tag/v3.1.2)
  executable, `sifdecoder`.
- A directory of [Standard Input Format (SIF) files](https://github.com/ralna/SIF).
  The examples use `ARWHEAD.SIF` and `SROSENBR.SIF`. Use files you trust.
  The decoder generates Fortran code that runs in your R process.

### Tell R where to find CUTEst

The installer looks for the CUTEst headers and library in `/usr/local`,
`/opt/homebrew` and `/usr`. When you open a problem, rcutest looks for
`sifdecoder` on your `PATH` and uses `MASTSIF` for the SIF directory.
If those defaults work for you, [skip to installation](#install-from-github).

Otherwise, add the paths to `~/.Renviron` so R remembers them between
sessions. If everything is under one directory, you only need to change
the first line of this example.

```text
RCUTEST_PREFIX=/path/to/cutest
RCUTEST_SIFDECODER=${RCUTEST_PREFIX}/bin/sifdecoder
RCUTEST_SIF_DIR=${RCUTEST_PREFIX}/sif
```

If the decoder or SIF files are elsewhere, use their full paths instead.
Keep the shared library in place after installation. If you start R in a
project with its own `.Renviron`, R reads that file in place of
`~/.Renviron`.

### Install from GitHub

We recommend [pak](https://pak.r-lib.org/) to install rcutest and its R
dependencies. If you don't already have pak, run `install.packages("pak")`.

**Start a fresh R session** after editing `~/.Renviron`. If you prefer to
set `RCUTEST_PREFIX` with `Sys.setenv()`, do that before your first call
to pak in the session. Otherwise pak's background process can miss the new
setting and the installer won't find `cutest.h`.

```r
pak::pak("jlmelville/rcutest")
```

### Check the installation

```r
library(rcutest)
cutest_check(build = TRUE)
```

Look for `TRUE` in the `ok` column and an initial value of 297 for ARWHEAD.
Use `cutest_check()` without the build if you don't have that file.

The package passed its tests with R 4.6.2, CUTEst 2.7.2 and SIFDecode 3.1.2
on macOS (Apple silicon, GNU Fortran 16.2) and Ubuntu 24.04 (x86-64, GNU
Fortran 13.3). The [Linux CI setup script](.github/download-cutest.sh)
downloads the x86-64 libraries, decoder and three test problems into a
new directory.

## License and acknowledgments

rcutest is available under the [MIT License](LICENSE.md).

Thanks to Nick Gould, Dominique Orban and Philippe Toint for CUTEst,
SIFDecode and the SIF collection. These are installed separately and
retain their own licenses. [CUTEst](https://github.com/ralna/CUTEst/blob/v2.7.2/LICENSE)
and the [SIF collection](https://github.com/ralna/SIF/blob/6176c34abefa4444c6f4e65c5bfd5d88e4a20d75/LICENSE)
use the BSD 3-Clause license.
[SIFDecode](https://github.com/ralna/SIFDecode/blob/v3.1.2/LICENSE)
uses the GNU Lesser General Public License, version 2.1 or later.
