#!/usr/bin/env Rscript
# Factorial analysis (MCA) only: the same settings as step 4 of 04_conceptual.R.
# Separate so that it can be re-run without the memory-heavy thematic analyses.
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
corpus <- commandArgs(TRUE)[1]; if (is.na(corpus)) corpus <- "primary-curated"
M <- load_corpus(corpus); big <- nrow(M) > 4000
out <- file.path(SYN_DIR, corpus)
CS <- conceptualStructure(M, field = "DE", method = "MCA", minDegree = if (big) 60 else 15, clust = "auto", k.max = 6,
                          stemming = FALSE, labelsize = 8, documents = 10, graph = FALSE, synonyms = SYNONYMS, remove.terms = STOPWORDS)
g <- CS$graph_terms
g$layers <- Filter(function(l) !inherits(l$geom, "GeomCustomAnn"), g$layers)
save_pdf(g + labs(title = NULL) + theme(text = element_text(size = 9)), paste0(corpus, "-factorial-terms.pdf"), 7.5, 6)
write_csv(tibble::rownames_to_column(as.data.frame(CS$km.res$data.clust), "word"), file.path(out, "factorial-words.csv"))
eig <- CS$res$eig; if (!is.null(eig)) write_csv(as.data.frame(eig) %>% tibble::rownames_to_column("dim"), file.path(out, "factorial-eigen.csv"))
cat("factorial done\n")
