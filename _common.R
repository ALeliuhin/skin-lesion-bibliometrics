# Helpers for the website. Every number comes from the files in results/.
suppressMessages({library(readr); library(dplyr); library(knitr); library(jsonlite)})
syn <- function(corpus, f) read_csv(file.path("results/synthesis", corpus, f), show_col_types = FALSE)
cur <- fromJSON("results/curation/curation-summary.json")$primary
oa <- fromJSON("results/openalex/summary.json")
spot <- fromJSON("results/curation/spot-check-summary.json")
n <- function(x) format(x, big.mark = ",", trim = TRUE)
ex <- function(rx) { i <- grep(rx, names(cur$excluded_by_basis)); if (length(i)) cur$excluded_by_basis[[i]] else 0L }
country <- function(x) { x <- tools::toTitleCase(tolower(x)); ifelse(x == "Usa", "USA", x) }
