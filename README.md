# rcutest

Evaluate unconstrained CUTEst problems from R using your own optimizer. The
package uses local SIF files and a separate CUTEst installation. It supports
double precision, standard integers and problems without finite bounds.

## Installation

On macOS or Linux, install the [CUTEst](https://github.com/ralna/CUTEst)
headers and shared double-precision library. A static library alone will not
work. Install the standalone [SIFDecode](https://github.com/ralna/SIFDecode)
decoder and configure R's Fortran compiler to build problems. Use a trusted
local [SIF collection](https://github.com/ralna/SIF). The decoder generates
native code that will run inside your R process.

Install the R dependencies with `install.packages(c("digest", "processx"))`.
From a local source checkout, point the installer at the directory containing
`include/cutest.h` and `lib/libcutest_double.dylib` (or `.so` on Linux).

```sh
export RCUTEST_PREFIX=/path/to/cutest
export RCUTEST_SIFDECODER=/path/to/bin/sifdecoder
export RCUTEST_SIF_DIR=/path/to/sif
R CMD INSTALL --preclean .
```

The installer also looks in `/usr/local`, `/opt/homebrew` and `/usr`.
At runtime the decoder defaults to `sifdecoder` on your path and the SIF
directory defaults to `MASTSIF`. Set the R options `rcutest.sifdecoder` and
`rcutest.sif_dir` to override those settings for a session.

The tested configuration uses Apple silicon, R 4.6.2, CUTEst 2.7.2,
SIFDecode 3.1.2 and GNU Fortran 16.2. The Linux build still needs
verification.

## Find a problem

```r
library(rcutest)
cutest_check()
head(cutest_catalog())
cutest_parameters("SROSENBR")
```

Use `cutest_check(build = TRUE)` to compile and evaluate a small ARWHEAD
problem. Pass `sif_dir` to select a different collection for a single call.
Classification is a hint. The package checks constraints and bounds on opening.

Use the parameter names and values listed for your file. For instance,
SROSENBR uses half the dimension as its parameter. To try an unlisted
value of a known parameter, use `force = TRUE`. For problems with multiple
starting points, select one with `start`. Keep `p$problem`, `p$configuration`
and `p$x0` alongside a fit to record exactly which input you used.

## Fit a problem

```r
library(rcutest)

fit <- with_cutest("ARWHEAD", function(p) {
  stats::optim(p$x0, p$fn, p$gr, method = "L-BFGS-B")
}, params = list(N = 100L))
fit$value
```

The problem closes automatically when your function returns or throws an
error. Keep numeric results and metadata for later use. Callbacks work only
while the problem is open. To compare optimizers, run them inside the same
function. With the optional **mize** package installed, you can call
`mize::mize(p$x0, p, method = "L-BFGS")` there.

## Explore interactively

```r
p <- cutest_open("SROSENBR", params = list("N/2" = 25L))
p$configuration
p$fg(p$x0)
p$hvp(p$x0, rep(1, length(p$x0)))
cutest_close(p)
```

Only one problem can be open per R process. Inside a function that manages
its own problem, call `on.exit(cutest_close(p), add = TRUE)` immediately after
opening. At the console, close the problem explicitly before opening another.

## Reuse compiled problems

The first call builds a problem in a temporary directory. Later calls can
reuse the matching library and decoded data in
`tools::R_user_dir("rcutest", "cache")`. Use a private, trusted directory for
this executable cache. Set `RCUTEST_CACHE_DIR` or the `rcutest.cache_dir`
option to choose another location. Set `options(rcutest.cache_dir = FALSE)`
to build each time without writing a persistent cache.

Use `rebuild = TRUE` on either opening function to refresh a build. This
is independent of `force`, which controls unlisted SIF parameter values.
