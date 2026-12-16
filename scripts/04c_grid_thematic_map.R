#!/usr/bin/env Rscript
# Parameter grid used to choose the thematic-map settings (see the methodology section).
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
M <- load_corpus(commandArgs(TRUE)[1])
GV <- function(v, d) { x <- Sys.getenv(v); if (nzchar(x)) strsplit(x, ",")[[1]] else d }
for (cl in GV("GRID_CL", c("louvain","walktrap","leiden","infomap","fast_greedy"))) for (n in as.integer(GV("GRID_N", c(250, 500)))) for (mf in as.integer(GV("GRID_MF", c(5, 10)))) {
  TM <- tryCatch(suppressWarnings(thematicMap(M, field="DE", n=n, minfreq=mf, cluster=cl, n.labels=3, synonyms=SYNONYMS, remove.terms=STOPWORDS, seed=SEED)), error=function(e) NULL)
  if (is.null(TM)) next
  c <- TM$clusters
  cat(sprintf("%-8s n=%d mf=%d k=%d | %s\n", cl, n, mf, nrow(c), paste(sprintf("%s(%d)", c$name, c$freq), collapse=", ")))
}
