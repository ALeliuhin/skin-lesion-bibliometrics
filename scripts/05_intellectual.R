#!/usr/bin/env Rscript
# SYNTHESIS -> Intellectual Structure (co-citation network, historiograph),
# clustering by bibliographic coupling (couplingMap), and the supporting
# ANALYSIS views: reference normalization, Most Local Cited References/Documents and
# Reference Publication Year Spectroscopy (RPYS).
# Usage: Rscript scripts/05_intellectual.R [primary-curated|primary-edge]
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
corpus <- commandArgs(TRUE)[1]; if (is.na(corpus)) corpus <- "primary-curated"
M <- load_corpus(corpus)
out <- file.path(SYN_DIR, corpus); dir.create(out, showWarnings = FALSE, recursive = TRUE)
big <- nrow(M) > 4000
t0 <- Sys.time(); tick <- function(msg) cat(sprintf("[%6.1f min] %s\n", as.numeric(difftime(Sys.time(), t0, units = "mins")), msg))

# ---- 0. Reference normalization ------------------------------------------------
# bibliometrix 5.5 applyReferenceMatching was tested first (Jaro-Winkler 0.9). On this
# corpus it produced wrong reference lists (documents citing HAM10000: 1,560 -> 28;
# unrelated references attached to documents), although a 100-document test was
# correct. It is therefore replaced by a conservative key-based normalization:
#   key = first-author surname + publication year + first six title words
# Each reference string is replaced by the most frequent spelling of its key.
# References without a parsable author, title or year are left unchanged.
AUTHOR_RX <- "^(?:[A-Z][A-Z'`\\-]*(?: [A-Z][A-Z'`\\-]*)* (?:[A-Z]\\.-?)+(?:[A-Z]\\.)*|ET AL\\.?)$"
ref_key <- function(r) {
  tok <- trimws(strsplit(r, ",")[[1]])
  i <- 1; while (i <= length(tok) && grepl(AUTHOR_RX, tok[i], perl = TRUE)) i <- i + 1
  if (i == 1 || i > length(tok)) return(NA_character_)
  surname <- sub(" [A-Z]\\..*$", "", tok[1])
  title <- sub("\\s*\\((19|20)[0-9]{2}\\).*$", "", tok[i])
  words <- strsplit(gsub("[^A-Z0-9 ]", " ", title), " +")[[1]]; words <- words[words != ""]
  yr <- regmatches(r, gregexpr("\\((19|20)[0-9]{2}\\)", r))[[1]]
  if (length(words) < 2 || length(yr) == 0) return(NA_character_)
  paste(surname, gsub("[()]", "", tail(yr, 1)), paste(head(words, 6), collapse = " "), sep = "|")
}
matched_file <- file.path(OUT, "cache", paste0(corpus, "-refnorm.rds"))
if (file.exists(matched_file)) {
  M <- readRDS(matched_file)
} else {
  refs <- lapply(strsplit(M$CR, ";"), function(x) unique(trimws(x[trimws(x) != ""])))
  u <- table(unlist(refs))                              # citing documents per raw string
  ru <- names(u)
  keys <- vapply(ru, ref_key, "", USE.NAMES = FALSE)
  canon <- tibble(raw = ru, n = as.integer(u), key = keys) %>%
    group_by(key) %>% mutate(canonical = ifelse(is.na(key), raw, raw[which.max(n)]), variants = n()) %>% ungroup()
  lut <- setNames(canon$canonical, canon$raw)
  M$CR <- vapply(refs, function(x) paste(unique(lut[x]), collapse = ";"), "")
  raw_ham <- sum(vapply(refs, function(x) any(grepl("HAM10000", x)), TRUE))
  ham_after <- sum(grepl("HAM10000", M$CR))
  cat("HAM10000-citing documents before/after normalization:", raw_ham, ham_after, "\n")
  stopifnot(ham_after >= 0.97 * raw_ham)  # canonical spellings may write "HAM 10000"
  write_csv(canon %>% filter(!is.na(key), variants > 1) %>% arrange(desc(variants), key) %>% head(2000),
            file.path(out, "reference-normalization-variants.csv"))
  saveRDS(M, matched_file)
  log_params("reference_normalization", list(method = "first-author surname + year + first six title words",
    unique_refs_before = length(ru), unique_refs_after = length(unique(canon$canonical)),
    parsed_share = round(mean(!is.na(keys)), 3), keys_with_variants = sum(table(keys[!is.na(keys)]) > 1)))
}
tick("reference normalization")

# ---- 1. Most local cited references and RPYS -----------------------------------
CR <- citations(M, field = "article", sep = ";")
lcr <- head(as.data.frame(CR$Cited, stringsAsFactors = FALSE), 100)
names(lcr) <- c("reference", "local_citations")
write_csv(lcr, file.path(out, "most-local-cited-references.csv"))
R <- rpys(M, sep = ";", timespan = c(1950, 2025), graph = FALSE)
write_csv(as.data.frame(R$rpysTable), file.path(out, "rpys.csv"))
write_csv(as.data.frame(R$CR) %>% group_by(Year) %>% slice_max(Freq, n = 3, with_ties = FALSE) %>% ungroup(),
          file.path(out, "rpys-top-references-per-year.csv"))
tick("local cited references + RPYS")

# ---- 2. Co-citation network ----------------------------------------------------
P_CC <- list(n_items = if (big) 300 else 150, plot_nodes = 50, normalize = NULL, cluster = "walktrap",
             community.repulsion = 0.1, type = "fruchterman")
NetCC <- biblioNetwork(M, analysis = "co-citation", network = "references", sep = ";", n = P_CC$n_items, shortlabel = TRUE)
set.seed(SEED)
pdf(file.path(FIG_DIR, paste0(corpus, "-cocitation.pdf")), width = 8, height = 7, useDingbats = FALSE)
cc <- networkPlot(NetCC, n = P_CC$plot_nodes, Title = "", type = P_CC$type, cluster = P_CC$cluster,
                  community.repulsion = P_CC$community.repulsion, size.cex = TRUE, size = 8, labelsize = 0.7,
                  label.cex = TRUE, label.n = 30, remove.isolates = TRUE, alpha = 0.6, edgesize = 2, seed = SEED)
dev.off()
write_csv(cc$cluster_res, file.path(out, "cocitation-clusters.csv"))
saveRDS(cc$graph, file.path(out, "cocitation-graph.rds"))
igraph::write_graph(cc$graph, file.path(out, "cocitation.net"), format = "pajek")
log_params("cocitation", P_CC)
tick("co-citation")

# ---- 3. Historiograph (direct citations inside the corpus) ---------------------
P_H <- list(min.citations = if (big) 5 else 2, nodes = 25)
H <- histNetwork(M, min.citations = P_H$min.citations, sep = ";", verbose = FALSE)
lcs <- H$histData %>% as.data.frame() %>% arrange(desc(LCS))
write_csv(lcs, file.path(out, "historiograph-documents.csv"))
pdf(file.path(FIG_DIR, paste0(corpus, "-historiograph.pdf")), width = 9, height = 6, useDingbats = FALSE)
hp <- histPlot(H, n = P_H$nodes, size = 3, labelsize = 2.6, label = "short", verbose = FALSE)
hg <- hp$g
hg$layers <- Filter(function(l) !inherits(l$geom, "GeomCustomAnn"), hg$layers)  # drop the package logo
print(hg + labs(title = NULL))
dev.off()
write_csv(as.data.frame(hp$layout %>% select(any_of(c("name", "x", "y", "color", "cluster", "years")))), file.path(out, "historiograph-layout.csv"))
log_params("historiograph", P_H)
tick("historiograph")

# ---- 4. Clustering by coupling (research fronts) -------------------------------
P_CM <- list(analysis = "documents", field = "CR", n = if (big) 500 else 250, impact.measure = "local",
             minfreq = if (big) 5 else 3, cluster = "walktrap", label.term = "DE", community.repulsion = 0)
CMAP <- couplingMap(M, analysis = P_CM$analysis, field = P_CM$field, n = P_CM$n, impact.measure = P_CM$impact.measure,
                    minfreq = P_CM$minfreq, cluster = P_CM$cluster, label.term = P_CM$label.term,
                    community.repulsion = P_CM$community.repulsion, size = 0.5, n.labels = 3, repel = TRUE)
save_pdf(CMAP$map + theme(text = element_text(size = 9)), paste0(corpus, "-coupling-map.pdf"), 7.5, 6)
write_csv(as.data.frame(CMAP$clusters), file.path(out, "coupling-clusters.csv"))
write_csv(as.data.frame(CMAP$data), file.path(out, "coupling-documents.csv"))
log_params("coupling", P_CM)
tick("coupling map")

write_params(paste0(corpus, "-intellectual-params.json"))
