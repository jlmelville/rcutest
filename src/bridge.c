#define R_NO_REMAP
#include <R.h>
#include <Rinternals.h>
#include <R_ext/Rdynload.h>
#include <R_ext/Visibility.h>
#include <stdbool.h>
#include <string.h>
#include <dlfcn.h>
#include <cutest.h>

/* CUTEst's trampoline and workspace are process-wide. Only one external
   pointer may own them. Clear it before reusing the workspace, even when
   setup failed. The package holds no R reference to the pointer. */
static struct {
    bool busy, loaded, file_open, setup;
    void *module;
    integer n;
    char name[FSTRING_LEN + 1];
} current;
static const integer unit = 42;

static void check(integer status, const char *operation) {
    if (status != 0)
        Rf_error("CUTEst %s failed (status %d)", operation, status);
}

static void check_handle(SEXP handle) {
    if (TYPEOF(handle) != EXTPTRSXP ||
        R_ExternalPtrTag(handle) != Rf_install("rcutest.problem"))
        Rf_error("Expected a problem from cutest_open()");
}

/* Also runs from a finalizer. Do not allocate, signal, or stop halfway. */
static integer release(SEXP handle) {
    if (R_ExternalPtrAddr(handle) != &current)
        return 0;

    R_ClearExternalPtr(handle);
    integer closed = 0, terminated = 0;
    if (current.file_open)
        FORTRAN_close(&unit, &closed);
    if (current.setup)
        CUTEST_uterminate(&terminated);
    if (current.loaded)
        CUTEST_unload_routines();
    if (current.module)
        dlclose(current.module);
    memset(&current, 0, sizeof current);
    return closed ? closed : terminated;
}

static void finalize(SEXP handle) {
    release(handle);
}

static SEXP end_problem(SEXP handle) {
    check_handle(handle);
    check(release(handle), "cleanup");
    return R_NilValue;
}

static SEXP reserve_problem(void) {
    if (current.busy)
        Rf_error("A CUTEst problem is already open (%s). Close it with cutest_close(p) first.",
                 current.name[0] ? current.name : "opening");
    SEXP handle = PROTECT(R_MakeExternalPtr(NULL, Rf_install("rcutest.problem"),
                                           R_NilValue));
    R_RegisterCFinalizerEx(handle, finalize, TRUE);
    current.busy = true;
    R_SetExternalPtrAddr(handle, &current);
    UNPROTECT(1);
    return handle;
}

static void load_problem(const char *path) {
    /* CUTEST_load_routines has no status result. A failed load can leave
       setup apparently successful and the evaluation pointers unusable. */
    current.module = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!current.module)
        Rf_error("Cannot load problem library: %s", dlerror());
    const char *symbols[] = {"elfun_", "group_", "range_"};
    for (size_t i = 0; i < sizeof symbols / sizeof *symbols; ++i) {
        if (!dlsym(current.module, symbols[i]))
            Rf_error("Problem library lacks %s", symbols[i]);
    }
    CUTEST_load_routines(path);
    current.loaded = true;
}

static SEXP start_problem(SEXP handle, SEXP library, SEXP data) {
    check_handle(handle);
    if (R_ExternalPtrAddr(handle) != &current || current.module)
        Rf_error("Invalid CUTEst opening");
    /* CUTEst 2.7.2 copies into a 256-byte Fortran filename. A shorter path
       can retain the previous suffix and open a different, empty file.
       Reading dimensions from that file terminates the R process. */
    const char *path = CHAR(STRING_ELT(data, 0));
    char filename[257];
    size_t length = strlen(path);
    if (length > sizeof filename - 1)
        Rf_error("CUTEst data path exceeds 256 bytes. Use a shorter temporary directory.");
    memset(filename, ' ', sizeof filename - 1);
    memcpy(filename, path, length);
    filename[sizeof filename - 1] = '\0';
    load_problem(CHAR(STRING_ELT(library, 0)));
    integer status, m;
    FORTRAN_open(&unit, filename, &status);
    check(status, "opening OUTSDIF.d");
    current.file_open = true;
    CUTEST_cdimen(&status, &unit, &current.n, &m);
    check(status, "reading dimensions");
    if (m != 0)
        Rf_error("Only unconstrained problems are supported (found %d constraints)", m);
    integer n = current.n;
    if (n <= 0)
        Rf_error("Invalid problem dimension %d", n);

    SEXP x = PROTECT(Rf_allocVector(REALSXP, n));
    double *lo = (double *) R_alloc((size_t) n, sizeof(double));
    double *hi = (double *) R_alloc((size_t) n, sizeof(double));
    const integer out = 6, buffer = 11;
    CUTEST_usetup(&status, &unit, &out, &buffer, &current.n, REAL(x), lo, hi);
    check(status, "setup");
    current.setup = true;
    FORTRAN_close(&unit, &status);
    check(status, "closing OUTSDIF.d");
    current.file_open = false;
    if (current.n != n)
        Rf_error("Problem dimension changed during setup");
    for (integer i = 0; i < n; ++i) {
        if (lo[i] > -CUTE_INF || hi[i] < CUTE_INF)
            Rf_error("Finite bounds are unsupported (variable %d)", i + 1);
    }
    CUTEST_probname(&status, current.name);
    check(status, "reading problem name");
    for (int i = FSTRING_LEN - 1; i >= 0 && current.name[i] == ' '; --i)
        current.name[i] = '\0';
    SEXP result = PROTECT(Rf_allocVector(VECSXP, 2));
    SET_VECTOR_ELT(result, 0, x);
    SET_VECTOR_ELT(result, 1, Rf_mkString(current.name));
    UNPROTECT(2);
    return result;
}

static void validate(SEXP handle, SEXP x) {
    check_handle(handle);
    if (R_ExternalPtrAddr(handle) != &current || !current.setup)
        Rf_error("This CUTEst problem is closed");
    if (TYPEOF(x) != REALSXP || XLENGTH(x) != current.n)
        Rf_error("Invalid CUTEst vector length or type");
}

static SEXP objective(SEXP handle, SEXP x) {
    validate(handle, x);
    integer status;
    double f;
    CUTEST_ufn(&status, &current.n, REAL(x), &f);
    check(status, "objective");
    return Rf_ScalarReal(f);
}

static SEXP gradient(SEXP handle, SEXP x) {
    validate(handle, x);
    integer status;
    SEXP g = PROTECT(Rf_allocVector(REALSXP, current.n));
    CUTEST_ugr(&status, &current.n, REAL(x), REAL(g));
    check(status, "gradient");
    UNPROTECT(1);
    return g;
}

static SEXP joint(SEXP handle, SEXP x) {
    validate(handle, x);
    integer status;
    double f;
    const logical grad = true;
    SEXP g = PROTECT(Rf_allocVector(REALSXP, current.n));
    CUTEST_uofg(&status, &current.n, REAL(x), &f, REAL(g), &grad);
    check(status, "joint evaluation");
    const char *names[] = {"fn", "gr", ""};
    SEXP result = PROTECT(Rf_mkNamed(VECSXP, names));
    SET_VECTOR_ELT(result, 0, Rf_ScalarReal(f));
    SET_VECTOR_ELT(result, 1, g);
    UNPROTECT(2);
    return result;
}

static SEXP product(SEXP handle, SEXP x, SEXP v) {
    validate(handle, x);
    validate(handle, v);
    integer status;
    const logical cached = false;
    SEXP result = PROTECT(Rf_allocVector(REALSXP, current.n));
    CUTEST_uhprod(&status, &current.n, &cached, REAL(x), REAL(v), REAL(result));
    check(status, "Hessian-vector product");
    UNPROTECT(1);
    return result;
}

#define STRINGIFY_(value) #value
#define STRINGIFY(value) STRINGIFY_(value)

static SEXP cutest_version(void) {
    return Rf_mkString(STRINGIFY(CUTEST_VERSION));
}

static const R_CallMethodDef methods[] = {
    {"cutest_version", (DL_FUNC) &cutest_version, 0},
    {"reserve_problem", (DL_FUNC) &reserve_problem, 0},
    {"start_problem", (DL_FUNC) &start_problem, 3},
    {"end_problem", (DL_FUNC) &end_problem, 1},
    {"objective", (DL_FUNC) &objective, 2},
    {"gradient", (DL_FUNC) &gradient, 2},
    {"joint", (DL_FUNC) &joint, 2},
    {"product", (DL_FUNC) &product, 3},
    {NULL, NULL, 0}
};

void attribute_visible R_init_rcutest(DllInfo *dll) {
    R_registerRoutines(dll, NULL, methods, NULL, NULL);
    R_useDynamicSymbols(dll, FALSE);
    R_forceSymbols(dll, TRUE);
}
