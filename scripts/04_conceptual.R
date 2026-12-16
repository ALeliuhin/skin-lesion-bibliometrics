#!/usr/bin/env Rscript
# SYNTHESIS -> Conceptual Structure: co-occurrence network, thematic map,
# thematic evolution and factorial analysis (MCA), plus Trend Topics.
# Usage: Rscript scripts/04_conceptual.R [primary-curated|primary-edge]
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
corpus <- commandArgs(TRUE)[1]; if (is.na(corpus)) corpus <- "primary-curated"
M <- load_corpus(corpus)
out <- file.path(SYN_DIR, corpus); dir.create(out, showWarnings = FALSE, recursive = TRUE)
big <- nrow(M) > 4000
FIELD <- "DE"  # author keywords; index keywords (ID) are absent from the export

# ---- 1. Co-occurrence network --------------------------------------------------
P_COOC <- list(field = FIELD, n = if (big) 60 else 50, normalize = "association", cluster = "walktrap",
               community.repulsion = 0.1, remove.isolates = TRUE, edges.min = 2)
NetMatrix <- biblioNetwork(M, analysis = "co-occurrences", network = "author_keywords", sep = ";",
                           synonyms = SYNONYMS, remove.terms = STOPWORDS)
set.seed(SEED)
pdf(file.path(FIG_DIR, paste0(corpus, "-cooccurrence.pdf")), width = 8, height = 7, useDingbats = FALSE)
net <- networkPlot(NetMatrix, normalize = P_COOC$normalize, n = P_COOC$n, Title = "", type = "fruchterman",
                   cluster = P_COOC$cluster, community.repulsion = P_COOC$community.repulsion, size.cex = TRUE,
                   size = 8, labelsize = 0.9, label.cex = TRUE, remove.isolates = TRUE, edges.min = P_COOC$edges.min,
                   alpha = 0.6, verbose = TRUE, seed = SEED)
dev.off()
write_csv(net$cluster_res, file.path(out, "cooccurrence-clusters.csv"))
igraph::write_graph(net$graph, file.path(out, "cooccurrence.net"), format = "pajek")  # opens in VOSviewer
saveRDS(net$graph, file.path(out, "cooccurrence-graph.rds"))
log_params("cooccurrence", P_COOC)

# ---- 2. Thematic map (strategic diagram) ---------------------------------------
P_TM <- list(field = FIELD, n = if (big) 750 else 300, minfreq = if (big) 5 else 10, cluster = "louvain",
             n.labels = 3, ngrams = 1, seed = SEED)
TM <- thematicMap(M, field = FIELD, n = P_TM$n, minfreq = P_TM$minfreq, cluster = P_TM$cluster, # chosen with 04c grid (louvain, 750 words: 7 themes)
                  n.labels = P_TM$n.labels, repel = TRUE, synonyms = SYNONYMS, remove.terms = STOPWORDS, seed = SEED)
save_pdf(TM$map + theme(text = element_text(size = 9)), paste0(corpus, "-thematic-map.pdf"), 7.5, 6)
clusters <- TM$clusters %>% select(any_of(c("name", "groups", "label", "freq", "centrality", "density", "rcentrality", "rdensity", "color")))
write_csv(clusters, file.path(out, "thematic-map-clusters.csv"))
words <- TM$words %>% as.data.frame()
write_csv(words, file.path(out, "thematic-map-words.csv"))
# Representative documents per theme (highest pagerank/relevance inside the cluster).
if (!is.null(TM$documentToClusters)) {
  d2c <- TM$documentToClusters
  write_csv(as.data.frame(d2c), file.path(out, "thematic-map-documents.csv"))
}
log_params("thematic_map", P_TM)

# ---- 3. Thematic evolution -----------------------------------------------------
if (min(M$PY) <= 2019) {
  P_TE <- list(field = FIELD, years = c(2019, 2022), n = if (big) 600 else 300, minFreq = if (big) 10 else 3,
               cluster = "louvain", periods = c("2017-2019", "2020-2022", "2023-2025"),
               note = "walktrap collapses 2023-2025 into 2 themes at this n; louvain chosen after a documented grid")
  TE <- thematicEvolution(M, field = FIELD, years = P_TE$years, n = P_TE$n, minFreq = P_TE$minFreq,
                          cluster = P_TE$cluster, synonyms = SYNONYMS, remove.terms = STOPWORDS, seed = SEED)
  write_csv(as.data.frame(TE$Nodes), file.path(out, "thematic-evolution-nodes.csv"))
  write_csv(as.data.frame(TE$Edges), file.path(out, "thematic-evolution-edges.csv"))
  for (i in seq_along(TE$TM)) {
    write_csv(TE$TM[[i]]$clusters %>% select(any_of(c("name", "label", "freq", "centrality", "density", "rcentrality", "rdensity"))),
              file.path(out, sprintf("thematic-evolution-period%d-clusters.csv", i)))
    save_pdf(TE$TM[[i]]$map + theme(text = element_text(size = 9)), sprintf("%s-thematic-period%d.pdf", corpus, i), 7, 5.5)
  }
  if (!is.null(TE$check) && !TE$check) warning("thematicEvolution reported an empty period")
  log_params("thematic_evolution", P_TE)
}

# ---- 4. Factorial analysis (MCA) -----------------------------------------------
P_CS <- list(field = FIELD, method = "MCA", minDegree = if (big) 60 else 15, clust = "auto", k.max = 6)
CS <- tryCatch(conceptualStructure(M, field = FIELD, method = P_CS$method, minDegree = P_CS$minDegree,
                                   clust = P_CS$clust, k.max = P_CS$k.max, stemming = FALSE, labelsize = 8,
                                   documents = 10, graph = FALSE, synonyms = SYNONYMS, remove.terms = STOPWORDS),
               error = function(e) { message("MCA failed: ", conditionMessage(e)); NULL })
if (!is.null(CS)) {
  g_mca <- CS$graph_terms
  g_mca$layers <- Filter(function(l) !inherits(l$geom, "GeomCustomAnn"), g_mca$layers)  # drop the package logo
  save_pdf(g_mca + labs(title = NULL) + theme(text = element_text(size = 9)), paste0(corpus, "-factorial-terms.pdf"), 7.5, 6)
  write_csv(tibble::rownames_to_column(as.data.frame(CS$km.res$data.clust), "word"), file.path(out, "factorial-words.csv"))
  log_params("factorial", P_CS)
}

# ---- 5. Trend topics (ANALYSIS -> Words), supports RQ2 -------------------------
P_TT <- list(field = FIELD, timespan = c(2017, 2025), min.freq = if (big) 15 else 5, n.items = 3)
TT <- fieldByYear(M, field = FIELD, timespan = P_TT$timespan, min.freq = P_TT$min.freq, n.items = P_TT$n.items,
                  synonyms = SYNONYMS, remove.terms = STOPWORDS, graph = FALSE)
write_csv(as.data.frame(TT$df_graph), file.path(out, "trend-topics.csv"))
log_params("trend_topics", P_TT)

write_params(paste0(corpus, "-conceptual-params.json"))
cat("conceptual done:", corpus, nrow(M), "records\n")
