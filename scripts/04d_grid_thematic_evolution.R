#!/usr/bin/env Rscript
# Parameter grid used to choose the thematic-evolution settings (see the methodology section).
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
M <- load_corpus("primary-curated")
for (cl in c("walktrap","louvain")) for (n in c(300, 600)) for (mf in c(10, 25)) {
  TE <- tryCatch(suppressWarnings(thematicEvolution(M, field="DE", years=c(2019,2022), n=n, minFreq=mf, cluster=cl, synonyms=SYNONYMS, remove.terms=STOPWORDS, seed=SEED)), error=function(e) NULL)
  if (is.null(TE)) { cat(cl, n, mf, "ERROR\n"); next }
  cat(sprintf("== %s n=%d minFreq=%d\n", cl, n, mf))
  for (i in seq_along(TE$TM)) { c <- TE$TM[[i]]$clusters; cat(sprintf("  P%d k=%d: %s\n", i, nrow(c), paste(sprintf("%s(%d)", c$name, c$freq), collapse=", "))) }
}
