`%>%` = magrittr::`%>%`

# Start pkgtools vignette standalones ----
local({
  requirements <- list(
    base64enc = "*",
    dplyr = "*",
    flextable = "*",
    fs = "*",
    ggplot2 = "*",
    grDevices = "*",
    htmltools = "*",
    huxtable = "*",
    knitr = "*",
    magrittr = "*",
    officer = "*",
    pdftools = "*",
    purrr = "*",
    ragg = "*",
    readr = "*",
    rlang = "*",
    rmarkdown = "*",
    rstudioapi = "*",
    rsvg = "*",
    scales = "*",
    stats = "*",
    stringr = "*",
    svglite = "*",
    systemfonts = "*",
    testthat = "*",
    tibble = "*",
    tidyr = "*",
    tidyselect = "*",
    utils = "*"
  )
  r_files <- c("standalone-directory-utils.R" = "../R/import-standalone-directory-utils.R")
  vignette_files <- c(
    "import-standalone-file-output-utils.R",
    "import-standalone-ggplot-utils.R",
    "import-standalone-huxtable-utils.R"
  )
  package <- "pitw"
  target <- parent.env(environment())
  for (pkg in names(requirements)) {
    versions <- requirements[[pkg]]
    installed <- requireNamespace(pkg, quietly = TRUE)
    if (installed) {
      version <- getNamespaceVersion(pkg)
      for (requirement in setdiff(versions, "*")) {
        parts <- strsplit(requirement, " ", fixed = TRUE)[[1L]]
        compare <- get(parts[1L], envir = baseenv())
        installed <- installed && compare(version, numeric_version(parts[2L]))
      }
    }
    if (!installed) {
      stop(sprintf(
        "Vignette standalones require package %s (%s).",
        pkg,
        paste(versions, collapse = ", ")
      ), call. = FALSE)
    }
  }
  if (all(file.exists(r_files))) {
    standalone_env <- new.env(parent = target)
    for (file in r_files) sys.source(file, envir = standalone_env)
  } else {
    if (is.null(package) || !requireNamespace(package, quietly = TRUE)) {
      stop(paste(
        "Cannot load R standalone dependencies:",
        paste(r_files[!file.exists(r_files)], collapse = ", ")
      ), call. = FALSE)
    }
    standalone_env <- new.env(parent = asNamespace(package))
  }
  for (file in vignette_files) sys.source(file, envir = standalone_env)
  list2env(as.list(standalone_env, all.names = TRUE), envir = target)
})
# End pkgtools vignette standalones ----
