# Keep the decoder's spelling. For example, -param ZETA=2 can be ignored
# when the SIF advertises ZETA=2.0.
parameter_choices <- function(decoder, file, dir) {
  output <- run_tool(decoder, c("-show", file), dir, "Reading SIF parameters")
  lines <- trimws(strsplit(output, "\n", fixed = TRUE)[[1L]])
  rows <- grep("^[^[:space:]=]+=", lines, value = TRUE)
  if (!length(rows) && !grepl("no parameters", output, ignore.case = TRUE)) {
    stop("Unrecognized sifdecoder -show output:\n", output, call. = FALSE)
  }
  literal <- sub("[[:space:]].*", "", sub("^[^=]+=", "", rows))
  value <- suppressWarnings(as.numeric(chartr("dD", "eE", literal)))
  if (any(!is.finite(value)) || any(!grepl("\\([IR]E\\)", rows))) {
    stop("Unsupported SIF parameter description for ", file, call. = FALSE)
  }
  name <- sub("=.*", "", rows)
  # -show marks every active assignment as a default. The last active
  # assignment for each parameter supersedes the earlier ones.
  default <- grepl("-default value-", rows, fixed = TRUE)
  default[default] <- !duplicated(name[default], fromLast = TRUE)
  data.frame(
    name = name,
    value = value,
    literal = literal,
    integer = grepl("(IE)", rows, fixed = TRUE),
    default = default
  )
}

resolve_parameters <- function(choices, params, force) {
  if (!is.logical(force) || length(force) != 1L || is.na(force)) {
    stop("force must be TRUE or FALSE", call. = FALSE)
  }
  if (
    !is.list(params) ||
      is.data.frame(params) ||
      (length(params) &&
        (is.null(names(params)) ||
          anyNA(names(params)) ||
          any(!nzchar(names(params))) ||
          anyDuplicated(names(params))))
  ) {
    stop("params must be a list with unique, non-empty names", call. = FALSE)
  }
  defaults <- choices[choices$default, ]
  effective <- as.list(stats::setNames(defaults$value, defaults$name))
  settings <- character()
  for (key in names(params)) {
    rows <- choices[choices$name == key, ]
    if (!nrow(rows)) {
      stop("Unknown SIF parameter: ", key, call. = FALSE)
    }
    value <- params[[key]]
    if (
      !is.numeric(value) ||
        length(value) != 1L ||
        !is.null(dim(value)) ||
        !is.finite(value)
    ) {
      stop(key, " must be a finite number", call. = FALSE)
    }
    if (
      rows$integer[1L] &&
        (abs(value) > .Machine$integer.max || value != trunc(value))
    ) {
      stop(key, " must be a whole number in integer range", call. = FALSE)
    }
    index <- match(value, rows$value)
    if (!is.na(index)) {
      literal <- rows$literal[index]
    } else if (!force) {
      stop(
        key,
        "=",
        value,
        " is not listed. Use force = TRUE to request it.",
        call. = FALSE
      )
    } else {
      literal <- format(
        value,
        digits = 12L,
        scientific = FALSE,
        trim = TRUE,
        decimal.mark = "."
      )
      if (nchar(literal) > 12L || as.numeric(literal) != value) {
        stop("Cannot represent ", key, " in a SIF numeric field", call. = FALSE)
      }
    }
    settings <- c(settings, paste0(key, "=", literal))
    effective[[key]] <- as.numeric(value)
  }
  args <- if (length(settings)) {
    c(if (force) "-force", "-param", paste(settings, collapse = ","))
  }
  list(args = args, params = effective)
}
