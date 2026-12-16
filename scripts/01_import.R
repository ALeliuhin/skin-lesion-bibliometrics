#!/usr/bin/env Rscript
# Import one raw Scopus CSV export into a bibliometrix data frame and cache it.
# Usage: Rscript scripts/01_import.R primary
# Raw exports are read only. The cached RDS is the unmodified convert2df output.
suppressMessages(library(bibliometrix))
args <- commandArgs(TRUE)
corpus <- args[1]
root <- normalizePath(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), ".."))
src <- c(
  primary = "data/raw/scopus-primary.csv"
)[[corpus]]
t0 <- Sys.time()
M <- convert2df(file.path(root, src), dbsource = "scopus", format = "csv")
M$SOURCE_FILE <- src
out <- file.path(root, "results/cache", paste0(corpus, "-raw.rds"))
saveRDS(M, out)
cat(corpus, nrow(M), "records;", format(Sys.time() - t0), "->", out, "\n")
