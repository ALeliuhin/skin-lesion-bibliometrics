#!/usr/bin/env Rscript
# SYNTHESIS -> Social Structure: country and institution collaboration networks.
# Countries come from all author affiliations (AU_CO); the export has no
# correspondence address, so corresponding-author countries are not available.
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
corpus <- commandArgs(TRUE)[1]; if (is.na(corpus)) corpus <- "primary-curated"
M <- load_corpus(corpus)
out <- file.path(SYN_DIR, corpus); dir.create(out, showWarnings = FALSE, recursive = TRUE)
M <- metaTagExtraction(M, "AU_CO")

P_CO <- list(network = "countries", plot_nodes = 30, normalize = "association", cluster = "walktrap")
NetCO <- biblioNetwork(M, analysis = "collaboration", network = "countries", sep = ";")
set.seed(SEED)
pdf(file.path(FIG_DIR, paste0(corpus, "-country-collaboration.pdf")), width = 7.5, height = 6.5, useDingbats = FALSE)
co <- networkPlot(NetCO, n = P_CO$plot_nodes, Title = "", type = "fruchterman", cluster = P_CO$cluster,
                  normalize = P_CO$normalize, size.cex = TRUE, size = 10, labelsize = 0.9, label.cex = TRUE,
                  remove.isolates = TRUE, alpha = 0.6, edgesize = 3, seed = SEED, community.repulsion = 0)
dev.off()
write_csv(co$cluster_res, file.path(out, "country-collaboration-clusters.csv"))
saveRDS(co$graph, file.path(out, "country-collaboration-graph.rds"))

# Country output and multi-country share (all-author counting, documented in the paper).
cc <- strsplit(M$AU_CO, ";")
per_doc <- lapply(cc, function(x) unique(trimws(x[!is.na(x) & x != ""])))
ct <- tibble(country = unlist(per_doc)) %>% count(country, name = "documents", sort = TRUE)
mcp <- tibble(country = unlist(per_doc), multi = rep(lengths(per_doc) > 1, lengths(per_doc))) %>%
  group_by(country) %>% summarise(multi_country_docs = sum(multi), .groups = "drop")
ct <- ct %>% left_join(mcp, by = "country") %>% mutate(multi_country_share = round(multi_country_docs / documents, 3))
write_csv(ct, file.path(out, "country-production.csv"))
# Strongest country pairs.
pairs <- do.call(rbind, lapply(per_doc[lengths(per_doc) > 1], function(x) t(combn(sort(x), 2))))
if (!is.null(pairs)) write_csv(as.data.frame(pairs) %>% count(V1, V2, name = "co_documents", sort = TRUE) %>% head(30),
                               file.path(out, "country-pairs.csv"))
log_params("country_collaboration", c(P_CO, counting = "all-author full counting"))

P_IN <- list(network = "universities", plot_nodes = 40, normalize = "association")
NetUN <- biblioNetwork(M, analysis = "collaboration", network = "universities", sep = ";")
set.seed(SEED)
pdf(file.path(FIG_DIR, paste0(corpus, "-institution-collaboration.pdf")), width = 8, height = 7, useDingbats = FALSE)
un <- networkPlot(NetUN, n = P_IN$plot_nodes, Title = "", type = "fruchterman", cluster = "walktrap",
                  normalize = P_IN$normalize, size.cex = TRUE, size = 8, labelsize = 0.6, label.cex = TRUE,
                  remove.isolates = TRUE, alpha = 0.6, edgesize = 3, seed = SEED, community.repulsion = 0)
dev.off()
write_csv(un$cluster_res, file.path(out, "institution-collaboration-clusters.csv"))
saveRDS(un$graph, file.path(out, "institution-collaboration-graph.rds"))
log_params("institution_collaboration", P_IN)
write_params(paste0(corpus, "-social-params.json"))
cat("social done\n")
