#!/usr/bin/env Rscript
# Curate the imported Scopus collections (bibliometrix APPRAISAL step, scripted).
#
# Rules are applied in a fixed order. Each record receives the first rule that
# excludes it, so the PRISMA counts are disjoint. A human ASReview decision
# always overrides a text rule: "relevant" keeps a record that a rule would
# exclude; "irrelevant" excludes a record that the rules would keep.
#
# Inputs : results/cache/primary-raw.rds (01_import.R)
#          data/screening-labels.csv (human screening labels)
# Outputs: results/curation/*  (see end of file)
suppressMessages({library(bibliometrix); library(dplyr); library(readr); library(jsonlite)})

root <- normalizePath(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), ".."))
out_dir <- file.path(root, "results")
cache <- file.path(out_dir, "cache")
cur_dir <- file.path(out_dir, "curation")
dir.create(cur_dir, showWarnings = FALSE, recursive = TRUE)
SEED <- 42

# ---- Rule vocabulary (case-insensitive regular expressions, documented in the paper) ----
RX <- list(
  skin = "skin|melanom|dermo?scop|dermatoscop|dermatolog|cutaneous|teledermat|nevus|nevi\\b|naev|isic|ham10000|keratos|acral|lentigo",
  image = "imag|photo|camera|smartphone|vision|pixel|visual|video|dermo?scop|dermatoscop|spectroscop|hyperspectral|microscop|isic|ham10000|ph2|lesion segmentation|thermograph|optical coherence",
  # Version 2 (after the blind spot-check: R5 v1 wrongly excluded 12 of 50 sampled records,
  # all CNN-type lesion classifiers that never write "image"): a vision-model term also
  # counts as image-based evidence.
  vision_model = "\\bcnns?\\b|convolution|deep learning|deep neural|neural network|efficientnet|resnet|vgg|yolo|densenet|inception|mobilenet|xception|alexnet|u-?net|transformer|segmentation|lesion classification|lesion detection|skin lesion",
  compute = "learning|neural|network|cnn|transformer|artificial intelligence|\\bai\\b|computer vision|classif|segment|detect|recogni|algorithm|machine|automat|computer-aided|computer aided|feature extraction|svm|support vector|random forest|fuzzy|ensemble|comput|software|\\bapps?\\b|mobile application|smartphone|image processing|image analysis|watermark|encrypt|colou?r calibration",
  # Edge-focus subset B: deployment and efficiency vocabulary of the research direction.
  edge = paste0("mobile|smartphone|smart phone|edge comput|edge device|edge ai|edge intelligence|embedded|on-device|on device|",
                "lightweight|light-weight|low-cost device|quantiz|quantis|pruning|pruned|knowledge distillation|tinyml|tiny ml|",
                "raspberry|jetson|android|\\bios\\b|low-power|low power|resource-constrained|resource constrained|microcontroller|",
                "fpga|tflite|tensorflow lite|onnx|mobilenet|squeezenet|shufflenet|ghostnet|federated|point-of-care|point of care|portable")
)
KEEP_TYPES <- c("ARTICLE", "CONFERENCE PAPER", "REVIEW")

text_of <- function(M) tolower(paste(M$TI, M$AB, M$DE))
has <- function(txt, rx) grepl(rx, txt, perl = TRUE)

read_labels <- function(path) {
  x <- read_csv(path, col_types = cols(.default = col_character()), progress = FALSE)
  tibble(UT = toupper(trimws(x$EID)), asreview = recode(x$included, `1` = "relevant", `0` = "irrelevant", .default = "unseen", .missing = "unseen"))
}

curate <- function(corpus, label_file) {
  M <- readRDS(file.path(cache, paste0(corpus, "-raw.rds")))
  M$UT <- toupper(trimws(M$UT))
  stopifnot(!anyNA(M$UT))
  labels <- read_labels(file.path(root, label_file))
  M <- M %>% left_join(labels, by = "UT") %>% mutate(asreview = coalesce(asreview, "unseen"))
  txt <- text_of(M)
  # A shared DOI alone is not a duplicate: some conference publishers reuse DOIs.
  # Records are duplicates when the EID repeats, or when DOI and normalized title both repeat.
  tkey <- paste(toupper(M$DI), gsub("[^A-Z0-9]", "", toupper(M$TI)))
  dup <- duplicated(M$UT) | (duplicated(tkey) & !is.na(M$DI) & M$DI != "")
  rule <- case_when(
    dup ~ "R1 duplicate (EID, or DOI + title)",
    !(toupper(M$DT) %in% KEEP_TYPES) ~ "R2 document type (retracted/other)",
    is.na(M$PY) | M$PY < 2017 | M$PY > 2025 ~ "R3 outside 2017-2025",
    corpus == "primary" & !has(txt, RX$skin) ~ "R4 no skin-specific term",
    corpus == "primary" & !has(txt, RX$image) & !has(txt, RX$vision_model) ~ "R5 no image-based or vision-model term",
    !has(txt, RX$compute) ~ "R6 no computational term",
    TRUE ~ NA_character_
  )
  # Human decisions override text rules (R1-R3 are formal boundaries and are never overridden).
  formal <- !is.na(rule) & substr(rule, 1, 2) %in% c("R1", "R2", "R3")
  M$rule <- rule
  M$decision <- case_when(
    formal ~ "excluded",
    M$asreview == "relevant" ~ "included",
    M$asreview == "irrelevant" ~ "excluded",
    is.na(rule) ~ "included",
    TRUE ~ "excluded"
  )
  M$decision_basis <- case_when(
    formal ~ rule,
    M$asreview == "relevant" & !is.na(rule) ~ "ASReview relevant (overrides rule)",
    M$asreview == "relevant" ~ "ASReview relevant",
    M$asreview == "irrelevant" ~ "H ASReview irrelevant",
    !is.na(rule) ~ rule,
    TRUE ~ "rules passed (not manually screened)"
  )
  M$edge_focus <- M$decision == "included" & has(txt, RX$edge)
  M$corpus <- corpus
  M
}

prisma_counts <- function(M) {
  list(
    identified = nrow(M),
    excluded_by_basis = as.list(table(M$decision_basis[M$decision == "excluded"])),
    included = sum(M$decision == "included"),
    included_manual_relevant = sum(M$decision == "included" & M$asreview == "relevant"),
    included_rules_only = sum(M$decision == "included" & M$asreview != "relevant"),
    overridden_by_relevant_label = sum(M$decision_basis == "ASReview relevant (overrides rule)"),
    edge_focus = sum(M$edge_focus),
    included_years = as.list(table(M$PY[M$decision == "included"]))
  )
}

spot_sample <- function(M, n = 50) {
  set.seed(SEED)
  pick <- function(d, k) d[sample(nrow(d), min(k, nrow(d))), ]
  ex <- M %>% filter(decision == "excluded", grepl("^R[4-7]", decision_basis))
  inc <- M %>% filter(decision == "included", asreview != "relevant")
  bind_rows(pick(ex, n) %>% mutate(sample = "excluded by rule"), pick(inc, n) %>% mutate(sample = "kept by rules")) %>%
    transmute(sample, corpus, EID = UT, year = PY, title = TI, abstract_start = substr(AB, 1, 400),
              author_keywords = DE, rule_basis = decision_basis,
              your_verdict = "", your_note = "") %>%
    slice_sample(prop = 1)  # shuffle so the two groups are mixed for blind checking
}

prim <- curate("primary", "data/screening-labels.csv")

summary_json <- list(
  generated = format(Sys.time(), "%Y-%m-%d %H:%M %Z"),
  bibliometrix = as.character(packageVersion("bibliometrix")),
  rules = RX, kept_document_types = KEEP_TYPES, seed = SEED,
  primary = prisma_counts(prim)
)
write_json(summary_json, file.path(cur_dir, "curation-summary.json"), auto_unbox = TRUE, pretty = TRUE)

for (M in list(prim)) {
  cn <- M$corpus[1]
  write_csv(M %>% transmute(EID = UT, DOI = DI, year = PY, document_type = DT, asreview, decision, decision_basis, edge_focus),
            file.path(cur_dir, paste0(cn, "-decisions.csv")))
  A <- M %>% filter(decision == "included")
  # Biblioshiny "Load" accepts an RData/RDS file containing a data frame named M.
  keep_cols <- setdiff(names(A), c("asreview", "rule", "decision", "decision_basis", "corpus"))
  out <- A[, keep_cols]; class(out) <- class(M)
  saveRDS(out, file.path(cache, paste0(cn, "-curated.rds")))
  if (cn == "primary") {
    B <- out[out$edge_focus, ]; class(B) <- class(M)
    saveRDS(B, file.path(cache, "primary-edge.rds"))
  }
}
# The first sample (spot-check-primary.csv) holds the reviewed verdicts on rules v1; keep it.
if (!file.exists(file.path(cur_dir, "spot-check-primary.csv"))) write_csv(spot_sample(prim), file.path(cur_dir, "spot-check-primary.csv"))
# Check sample for rules v2: 30 records that R5 v2 still excludes.
set.seed(SEED + 1)
r5 <- prim %>% filter(grepl("^R5", decision_basis))
if (!file.exists(file.path(cur_dir, "spot-check-r5v2.csv"))) write_csv(r5[sample(nrow(r5), min(30, nrow(r5))), ] %>% transmute(EID = UT, year = PY, title = TI, abstract_start = substr(AB, 1, 400), author_keywords = DE, your_verdict = "", your_note = ""),
          file.path(cur_dir, "spot-check-r5v2.csv"))

# Files for biblioshiny (Data -> Import or Load -> "Load bibliometrix file (.rdata)").
for (nm in c("primary-curated", "primary-edge")) {
  M <- readRDS(file.path(cache, paste0(nm, ".rds")))
  # biblioshiny splits these fields as text; all-missing columns must be character, not logical.
  for (v in names(M)) if (is.logical(M[[v]])) M[[v]] <- as.character(M[[v]])
  save(M, file = file.path(cur_dir, paste0(nm, ".RData")))
}
cat(toJSON(summary_json["primary"], auto_unbox = TRUE, pretty = TRUE), "\n")
