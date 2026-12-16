#!/usr/bin/env Rscript
# Propose a keyword thesaurus for the curated primary corpus.
#
# The method copies OpenRefine's "fingerprint" key-collision clustering and adds
# three documented extensions: (1) a parenthetical acronym is removed before
# keying, "convolutional neural network (cnn)" -> "convolutional neural network";
# (2) simple English plural endings are folded; (3) a curated acronym/model
# family table maps abbreviations and version suffixes to one label.
#
# Outputs (results/thesaurus/):
#   keywords-distinct.csv    one row per distinct author keyword with frequency;
#                            the file you open in OpenRefine
#   candidate-clusters.csv   every proposed merge group, for review
#   synonyms.txt             bibliometrix/biblioshiny format: "kept;variant;variant"
#   stopwords.txt            terms removed from conceptual maps (reason in comments)
suppressMessages({library(dplyr); library(readr); library(stringi); library(tidyr)})
root <- normalizePath(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), ".."))
out_dir <- file.path(root, "results/thesaurus")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
corpus <- commandArgs(TRUE)[1]; if (is.na(corpus)) corpus <- "primary-curated"
M <- readRDS(file.path(root, "results/cache", paste0(corpus, ".rds")))

kw <- tibble(kw = unlist(strsplit(tolower(M$DE[!is.na(M$DE)]), ";"))) %>%
  mutate(kw = stri_trim_both(stri_replace_all_regex(kw, "\\s+", " "))) %>%
  filter(kw != "", kw != "na") %>% count(kw, name = "freq", sort = TRUE)
write_csv(kw %>% rename(keyword = kw, frequency = freq), file.path(out_dir, "keywords-distinct.csv"))

# ---- (3) curated families: canonical label <- regular expression over the whole keyword ----
families <- tribble(
  ~canonical, ~rx,
  "convolutional neural network", "^(deep )?(cnns?|convolution(al)? neural net(work)?s?|convolutional networks?|convnets?|dcnns?)$",
  "deep learning", "^(dl|deep-learning|deep learning \\(dl\\)|deep learning techniques?|deep learning models?|deep learning methods?)$",
  "machine learning", "^(ml|machine learning \\(ml\\)|machine-learning|machine learning techniques?|machine learning algorithms?)$",
  "artificial intelligence", "^(ai|artificial intelligence \\(ai\\)|artificial intelligent)$",
  "vision transformer", "^(vit|vits|vision transformers?|vision transformer \\(vit\\))$",
  "transformer", "^(transformers?|transformer models?|transformer networks?)$",
  "generative adversarial network", "^(gans?|generative adversarial net(work)?s?|generative adversarial networks? \\(gans?\\))$",
  "explainable artificial intelligence", "^(xai|explainable ai|explainable artificial intelligence \\(xai\\)|explainability|interpretability|explainable ai \\(xai\\))$",
  "support vector machine", "^(svms?|support vector machines?)$",
  "transfer learning", "^(tl|transfer-learning)$",
  "computer-aided diagnosis", "^(cad|computer[- ]aided diagnos[ie]s|computer[- ]aided diagnosis \\(cad\\)|cad systems?)$",
  "internet of things", "^(iot|internet of things \\(iot\\))$",
  "federated learning", "^(fl|federated learning \\(fl\\))$",
  "knowledge distillation", "^(kd|distillation)$",
  "dermoscopy", "^(dermoscop(y|ic)( images?)?|dermatoscop(y|ic)( images?)?|dermoscopic imaging)$",
  "skin lesion", "^skin lesions?$",
  "skin cancer", "^skin cancers?$",
  "skin disease", "^skin diseases?$",
  "melanoma", "^(melanomas|malignant melanoma|cutaneous melanoma)$",
  "u-net", "^(u-?net|u net)$",
  "mobilenet", "^mobile ?net( ?v[0-9]+)?(-?(large|small))?$",
  "efficientnet", "^efficient ?net(-?b[0-9]|v2)*$",
  "resnet", "^res ?net-?[0-9]*$",
  "densenet", "^dense ?net-?[0-9]*$",
  "vgg", "^vgg-?(net)?-?[0-9]*$",
  "inception", "^inception ?(v[0-9]|-?resnet-?v?[0-9]?)?$",
  "yolo", "^yolo ?v?[0-9]*[a-z]?$",
  "isic dataset", "^isic( ?(archive|challenge|dataset|20[0-9]{2}))*$",
  "ham10000", "^ham ?10000( dataset)?$",
  "grad-cam", "^(grad-?cam\\+?\\+?|gradient-weighted class activation mapping)$",
  "attention mechanism", "^(attention|attention mechanisms?|attention modules?|self-attention)$",
  "image segmentation", "^(image segmentation|medical image segmentation)$",
  "data augmentation", "^(data augmentation|image augmentation|augmentation)$",
  "quantization", "^(quanti[sz]ation|model quanti[sz]ation)$",
  "edge computing", "^(edge computing|edge devices?|edge ai|edge intelligence)$",
  "mobile application", "^(mobile app(lication)?s?|smartphone app(lication)?s?|android app(lication)?s?)$"
)

fingerprint <- function(x) {
  x <- stri_trans_general(x, "Latin-ASCII")
  x <- stri_replace_all_regex(x, "\\s*\\([^)]*\\)\\s*", " ")      # (1) drop parenthetical acronym
  x <- stri_replace_all_regex(x, "[-_/]", " ")
  x <- stri_replace_all_regex(x, "[^a-z0-9 ]", "")
  toks <- stri_split_fixed(stri_trim_both(x), " ", omit_empty = TRUE)
  vapply(toks, function(t) {
    t <- ifelse(grepl("ies$", t) & nchar(t) > 4, sub("ies$", "y", t), t)            # (2) plurals
    t <- ifelse(grepl("[^su]s$", t) & nchar(t) > 3 & !grepl("(ss|is|us|sis)$", t), sub("s$", "", t), t)
    paste(sort(unique(t)), collapse = " ")
  }, "")
}

# Family patterns are matched after removing a parenthetical acronym and leading punctuation.
kw$norm <- stri_trim_both(stri_replace_all_regex(stri_replace_all_regex(kw$kw, "\\s*\\([^)]*\\)\\s*", " "), "^[^a-z0-9]+", ""))
kw$norm <- stri_replace_all_regex(kw$norm, "\\s+", " ")
kw$family <- NA_character_
for (i in seq_len(nrow(families))) {
  hit <- is.na(kw$family) & grepl(families$rx[i], kw$norm, perl = TRUE)
  kw$family[hit] <- families$canonical[i]
}
kw <- kw %>% mutate(key = ifelse(is.na(family), paste0("K:", fingerprint(kw)), paste0("F:", family)))

clusters <- kw %>% group_by(key) %>%
  mutate(n_variants = n(), total = sum(freq)) %>%
  filter(n_variants > 1) %>%
  arrange(desc(total), desc(freq)) %>%
  mutate(canonical = ifelse(startsWith(key, "F:"), sub("^F:", "", key), first(kw)),
         method = ifelse(startsWith(key, "F:"), "curated family table", "fingerprint key collision")) %>%
  ungroup()
write_csv(clusters %>% transmute(cluster_key = key, method, canonical, variant = kw, variant_frequency = freq, cluster_total = total),
          file.path(out_dir, "candidate-clusters.csv"))

syn <- clusters %>% group_by(canonical) %>%
  summarise(line = paste(c(first(canonical), setdiff(unique(kw), first(canonical))), collapse = ";"), total = sum(freq), .groups = "drop") %>%
  arrange(desc(total))
writeLines(syn$line, file.path(out_dir, "synonyms.txt"))

# Stop words: query-defining terms that occur in most clusters and generic method words.
# They are removed only from conceptual maps, never from the corpus.
stop <- c(
  "# query-defining domain terms (present by construction of the corpus)",
  "skin cancer", "skin lesion", "skin disease", "dermatology", "cancer", "skin", "melanoma",
  "# domain + task compounds that restate the query",
  "skin lesion classification", "skin cancer detection", "skin cancer classification", "melanoma detection",
  "melanoma classification", "skin disease classification", "skin disease detection", "skin lesion detection",
  "skin cancer diagnosis", "melanoma diagnosis", "skin lesion analysis", "skin cancer prediction",
  "# generic task and outcome words linked to almost every other keyword",
  "classification", "image classification", "detection", "diagnosis", "benign", "malignant",
  "medical imaging", "medical image analysis", "medical image classification", "feature extraction",
  "# umbrella method terms that link to nearly every keyword and hide sub-themes",
  "deep learning", "machine learning", "artificial intelligence", "neural network", "neural networks",
  "# evaluation words without topical content",
  "accuracy", "performance", "image processing", "computer vision"
)
# "segmentation" and the method keywords are kept: they separate sub-themes.
# Version 1 removed fewer terms; it produced only 3-4 hub-dominated themes (see analysis notes).
writeLines(stop, file.path(out_dir, "stopwords-rationale.txt"))
writeLines(stop[!startsWith(stop, "#")], file.path(out_dir, "stopwords.txt"))  # biblioshiny upload format

cat("distinct keywords:", nrow(kw), "| merge groups:", nrow(syn), "| variants merged:", sum(clusters$n_variants > 1) - nrow(syn), "\n")
print(head(syn, 25), n = 25)

# ---- OpenRefine review package ---------------------------------------------------
# keywords-for-openrefine.csv: "original" stays fixed; you cluster and edit "keyword".
# openrefine-family-merges.json: the curated family table as OpenRefine mass-edit
# operations (Undo/Redo -> Apply). Fingerprint/n-gram clustering is then done in
# OpenRefine itself, so the key-collision merges are accepted by a person.
write_csv(kw %>% transmute(original = kw, keyword = kw, frequency = freq), file.path(out_dir, "keywords-for-openrefine.csv"))
fam <- kw %>% filter(!is.na(family), kw != family) %>% group_by(family) %>% summarise(from = list(kw), .groups = "drop")
ops <- lapply(seq_len(nrow(fam)), function(i) list(
  op = "core/mass-edit", engineConfig = list(facets = list(), mode = "row-based"), columnName = "keyword",
  expression = "value", edits = list(list(from = I(fam$from[[i]]), fromBlank = FALSE, fromError = FALSE, to = fam$family[i])),
  description = paste0("Curated family merge -> ", fam$family[i])))
jsonlite::write_json(ops, file.path(out_dir, "openrefine-family-merges.json"), auto_unbox = TRUE, pretty = TRUE)
cat("OpenRefine package:", nrow(kw), "keywords,", length(ops), "family operations\n")
