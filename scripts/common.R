# Shared paths and helpers for the bibliometrix scripts.
suppressMessages({library(bibliometrix); library(dplyr); library(readr); library(jsonlite); library(ggplot2)})
ROOT <- normalizePath(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), ".."))
OUT <- file.path(ROOT, "results")
SYN_DIR <- file.path(OUT, "synthesis")
FIG_DIR <- file.path(ROOT, "figures")
dir.create(SYN_DIR, showWarnings = FALSE, recursive = TRUE)
dir.create(FIG_DIR, showWarnings = FALSE, recursive = TRUE)
SEED <- 1234

load_corpus <- function(name) readRDS(file.path(OUT, "cache", paste0(name, ".rds")))
read_list <- function(f) { x <- readLines(f, warn = FALSE); x[nzchar(trimws(x)) & !startsWith(x, "#")] }
SYNONYMS <- read_list(file.path(OUT, "thesaurus/synonyms.txt"))
STOPWORDS <- read_list(file.path(OUT, "thesaurus/stopwords.txt"))

save_pdf <- function(plot_expr, file, w = 7, h = 5) {
  pdf(file.path(FIG_DIR, file), width = w, height = h, useDingbats = FALSE)
  on.exit(dev.off())
  res <- plot_expr
  if (inherits(res, "ggplot")) print(res)
  invisible(res)
}
params_log <- list()
log_params <- function(analysis, ...) params_log[[analysis]] <<- list(...)
write_params <- function(file) write_json(params_log, file.path(SYN_DIR, file), auto_unbox = TRUE, pretty = TRUE)
tex_escape <- function(x) {
  x <- gsub("\\\\", "\\\\textbackslash{}", x)
  x <- gsub("([&%$#_{}])", "\\\\\\1", x)
  x <- gsub("~", "\\\\textasciitilde{}", x)
  x <- gsub("\\^", "\\\\textasciicircum{}", x)
  x
}
