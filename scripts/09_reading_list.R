#!/usr/bin/env Rscript
# Build the ranked reading list (source selection for the next step) and label
# the coupling clusters with distinctive author keywords.
#
# A corpus document is a candidate when it ranks highly on structural criteria:
#   LCS   local citations inside corpus A (historiograph)
#   TCpY  global citations per year since publication (Scopus snapshot)
#   CPL   normalized local citation score inside its coupling cluster (corpus B)
#   PR    PageRank inside its thematic-map theme (corpus B)
# The score is the mean percentile rank of the four criteria among corpus B
# documents. Foundations (cited references outside the corpus) come from the
# most locally cited references; variants are merged by first author and year.
source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), "common.R"))
OUTL <- file.path(OUT, "reading-list"); dir.create(OUTL, showWarnings = FALSE)
A <- load_corpus("primary-curated"); B <- load_corpus("primary-edge")
rd <- function(corpus, f) { p <- file.path(SYN_DIR, corpus, f); if (file.exists(p)) read_csv(p, show_col_types = FALSE) else NULL }
pct <- function(x) { x[is.na(x)] <- 0; if (all(x == 0)) return(rep(0, length(x))); rank(x, ties.method = "average") / length(x) }

# ---- Coupling cluster labels ---------------------------------------------------
syn_map <- local({
  s <- strsplit(toupper(SYNONYMS), ";")
  setNames(rep(trimws(sapply(s, `[`, 1)), lengths(s) - 1), trimws(unlist(lapply(s, `[`, -1))))
})
kw_of <- function(de) {
  k <- trimws(unlist(strsplit(toupper(de), ";"))); k <- k[k != "" & !is.na(k)]
  k <- ifelse(k %in% names(syn_map), syn_map[k], k)
  unique(k[!(k %in% toupper(STOPWORDS))])
}
label_coupling <- function(corpus, M) {
  docs <- rd(corpus, "coupling-documents.csv"); cl <- rd(corpus, "coupling-clusters.csv")
  if (is.null(docs)) return(NULL)
  docs <- docs %>% left_join(M %>% transmute(documents = SR, DE), by = "documents")
  all_kw <- table(unlist(lapply(M$DE, kw_of)))
  labs <- docs %>% group_by(Cluster) %>% group_modify(function(d, k) {
    t <- table(unlist(lapply(d$DE, kw_of)))
    t <- t[t >= 3]
    lift <- as.numeric(t) / nrow(d) / (as.numeric(all_kw[names(t)]) / nrow(M))
    sc <- as.numeric(t) * log1p(lift)
    top <- names(t)[order(-sc)][1:min(4, length(t))]
    tibble(label = paste(tolower(top), collapse = "; "), n_docs = nrow(d))
  }) %>% ungroup()
  out <- cl %>% select(group, freq, centrality, impact) %>% left_join(labs, by = c("group" = "Cluster"))
  write_csv(out, file.path(SYN_DIR, corpus, "coupling-clusters-labeled.csv"))
  out
}
cpA <- label_coupling("primary-curated", A); cpB <- label_coupling("primary-edge", B)
print(cpA); print(cpB)

# ---- Candidate scoring ---------------------------------------------------------
hist <- rd("primary-curated", "historiograph-documents.csv") %>% select(SR = Paper, LCS)
tmB <- rd("primary-edge", "thematic-map-documents.csv")
theme_pr <- if (!is.null(tmB)) tmB %>% transmute(SR, theme = Assigned_cluster, PR = pagerank) else tibble(SR = character(), theme = character(), PR = numeric())
cpdB <- rd("primary-edge", "coupling-documents.csv")
coup <- if (!is.null(cpdB)) cpdB %>% transmute(SR = documents, coupling_cluster = Cluster, CPL = NormalizedLocalCitationScore) %>%
  left_join(cpB %>% select(group, coupling_label = label), by = c("coupling_cluster" = "group")) else tibble(SR = character())

cand <- B %>% transmute(SR, EID = UT, DOI = DI, year = PY, title = TI, source = SO, TC = TC, TCpY = TC / pmax(1, 2026 - PY)) %>%
  left_join(hist, by = "SR") %>% left_join(theme_pr, by = "SR") %>% left_join(coup, by = "SR") %>%
  mutate(LCS = coalesce(LCS, 0L), PR = coalesce(PR, 0), CPL = coalesce(CPL, 0),
         p_LCS = pct(LCS), p_TCpY = pct(TCpY), p_CPL = pct(CPL), p_PR = pct(PR),
         score = round((p_LCS + p_TCpY + p_CPL + p_PR) / 4, 3))
top_flag <- function(p, lab) ifelse(p >= 0.95, lab, NA)
cand <- cand %>% mutate(reasons = trimws(paste(
  coalesce(top_flag(p_LCS, "high local citations;"), ""), coalesce(top_flag(p_TCpY, "high citations per year;"), ""),
  coalesce(top_flag(p_CPL, "central in coupling front;"), ""), coalesce(top_flag(p_PR, "central in theme;"), "")))) %>%
  arrange(desc(score))
# Two groups: deployment-specific works (the title names the deployment topic) and
# structural core works of corpus B. Records with the same normalized title are merged.
DEP_TITLE <- "mobile|smartphone|lightweight|light-weight|edge comput|edge device|edge ai|edge-based|embedded|on-device|quantiz|pruning|distill|compact|efficient|tiny|portable|real-time|federated|android|raspberry|fpga|low-cost|resource"
cand <- cand %>% mutate(tkey = gsub("[^A-Z0-9]", "", toupper(title)), deployment_in_title = grepl(DEP_TITLE, tolower(title))) %>%
  distinct(tkey, .keep_all = TRUE)
sel <- bind_rows(
  cand %>% filter(deployment_in_title) %>% slice_head(n = 25) %>% mutate(group = "deployment-specific"),
  cand %>% filter(!deployment_in_title) %>% slice_head(n = 15) %>% mutate(group = "structural core")
) %>% group_by(group) %>% mutate(rank = row_number()) %>% ungroup() %>% mutate(your_choice = "")
write_csv(sel %>% select(group, rank, score, year, title, source, DOI, EID, LCS, TC, TCpY, theme, coupling_label, reasons, your_choice),
          file.path(OUTL, "reading-list-candidates.csv"))

# ---- Foundations: most locally cited references (outside the corpus) -----------
lcr <- rd("primary-curated", "most-local-cited-references.csv")
fkey <- function(r) {
  au <- toupper(trimws(sub(",.*$", "", r)))
  yr <- regmatches(r, regexpr("\\((19|20)[0-9]{2}\\)", r)); yr <- ifelse(length(yr) == 0, NA, gsub("[()]", "", yr))
  paste(au, yr)
}
lcr$key <- vapply(lcr$reference, fkey, "")
found <- lcr %>% group_by(key) %>% summarise(reference = first(reference), local_citations = sum(local_citations), variants = n(), .groups = "drop") %>%
  arrange(desc(local_citations)) %>% slice_head(n = 25)
write_csv(found, file.path(OUTL, "foundations.csv"))

# ---- LaTeX tables --------------------------------------------------------------
short_title <- function(t, n = 70) { t <- tools::toTitleCase(tolower(t)); ifelse(nchar(t) > n, paste0(tex_escape(substr(t, 1, n - 1)), "\\ldots{}"), tex_escape(t)) }
first_au <- function(sr) paste0(tools::toTitleCase(tolower(sub(" .*$", "", sub(",.*$", "", sr)))), " et al.")
tab <- sel %>% filter(group == "deployment-specific") %>% slice_head(n = 15)
rows <- sprintf("%d & %s (%d) & %s & %d & %s & %.2f \\\\", tab$rank, tex_escape(first_au(tab$SR)), tab$year,
                short_title(tab$title, 75), tab$LCS, ifelse(is.na(tab$theme), "--", tex_escape(tab$theme)), tab$score)
writeLines(c("% Generated by scripts/09_reading_list.R -- do not edit by hand.",
             "\\begin{tabularx}{\\textwidth}{@{}rlXrlr@{}}", "\\toprule",
             "\\# & First author (year) & Title & LCS & Theme (corpus B) & Score \\\\", "\\midrule", rows, "\\bottomrule", "\\end{tabularx}"),
           file.path(FIG_DIR, "reading-list.tex"))

# ---- Final selection (made from the candidates; see final-selection.csv) ---------
fs_file <- file.path(OUTL, "final-selection.csv")
if (file.exists(fs_file)) {
  fs <- read_csv(fs_file, show_col_types = FALSE)
  au1 <- vapply(fs$EID, function(e) sub(";.*$", "", A$AU[match(e, A$UT)]), "")
  surname <- tools::toTitleCase(tolower(sub(" [A-Z]{1,3}(-[A-Z])?$", "", au1)))   # drop trailing initials
  fs$label <- paste0(surname, " et al. (", fs$year, ")")
  row <- function(d) sprintf("%d & %s & %s & %s & %s \\\\", d$no, tex_escape(d$label), short_title(d$title, 80), d$global_citations, tex_escape(d$reason))
  main <- fs %>% filter(group == "deployment-specific"); sup <- fs %>% filter(group != "deployment-specific")
  writeLines(c("% Generated by scripts/09_reading_list.R -- do not edit by hand.",
               "\\begin{tabularx}{\\textwidth}{@{}rp{2.6cm}Xrp{5.2cm}@{}}", "\\toprule",
               "\\# & Paper & Title & Cit. & Role for the next step \\\\", "\\midrule", row(main),
               "\\midrule", "\\multicolumn{5}{@{}l}{\\emph{Supplementary: safeguards (outside the deployment ranking)}} \\\\", row(sup),
               "\\bottomrule", "\\end{tabularx}"), file.path(FIG_DIR, "reading-list.tex"))
}

cat("reading list:", nrow(sel), "candidates; foundations:", nrow(found), "\n")
invisible(NULL)
