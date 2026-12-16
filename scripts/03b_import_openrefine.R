#!/usr/bin/env Rscript
# Convert the reviewed OpenRefine export into the bibliometrix synonym file.
# Input : results/thesaurus/openrefine-reviewed.csv
#         (columns original, keyword, frequency; exported from OpenRefine as CSV)
# Output: thesaurus/synonyms.txt (the automatic proposal is kept as synonyms-auto.txt)
suppressMessages({library(dplyr); library(readr)})
root <- normalizePath(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE))), ".."))
d <- file.path(root, "results/thesaurus")
x <- read_csv(file.path(d, "openrefine-reviewed.csv"), col_types = cols(.default = col_character())) %>%
  mutate(original = trimws(tolower(original)), keyword = trimws(tolower(keyword)), frequency = as.integer(frequency))
stopifnot(all(c("original", "keyword") %in% names(x)), !anyNA(x$keyword))
syn <- x %>% group_by(keyword) %>% filter(n() > 1 | any(original != keyword)) %>%
  summarise(line = paste(c(first(keyword), setdiff(unique(original), first(keyword))), collapse = ";"),
            total = sum(frequency, na.rm = TRUE), .groups = "drop") %>% arrange(desc(total))
if (!file.exists(file.path(d, "synonyms-auto.txt"))) file.copy(file.path(d, "synonyms.txt"), file.path(d, "synonyms-auto.txt"))
writeLines(syn$line, file.path(d, "synonyms.txt"))
cat("reviewed synonym groups:", nrow(syn), "\n")

# biblioshiny splits an uploaded synonym file on commas as well as on the chosen separator,
# so a variant such as "skin lesion, image classification" would map "skin lesion" and
# "image classification" onto one rare label. Write a comma-free copy for biblioshiny.
bs <- vapply(strsplit(syn$line, ";"), function(t) paste(t[!grepl(",", t)], collapse = ";"), "")
bs <- bs[lengths(strsplit(bs, ";")) > 1]
writeLines(bs, file.path(d, "synonyms-biblioshiny.txt"))
cat("biblioshiny synonym groups:", length(bs), "\n")
