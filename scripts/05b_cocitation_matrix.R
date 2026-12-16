#!/usr/bin/env Rscript
# Weighted co-citation matrix of the 50 most cited references (for the redrawn figure).
# networkPlot() returns an unweighted graph for co-citation, so the counts are taken
# from the biblioNetwork() matrix itself. Input: the reference-normalized corpus.
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
corpus <- commandArgs(TRUE)[1]; if (is.na(corpus)) corpus <- "primary-curated"
M <- readRDS(file.path(OUT, "cache", paste0(corpus, "-refnorm.rds")))
Net <- biblioNetwork(M, analysis = "co-citation", network = "references", sep = ";", n = 300, shortlabel = TRUE)
top <- names(sort(Matrix::diag(Net), decreasing = TRUE))[1:50]
saveRDS(as.matrix(Net[top, top]), file.path(SYN_DIR, corpus, "cocitation-matrix.rds"))
cat("co-citation matrix saved:", length(top), "references\n")
