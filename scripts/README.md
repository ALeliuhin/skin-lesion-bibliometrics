# Scripts, step by step

Run everything from the repository root with `bash scripts/run_all.sh`, or run one step at a time in the order below.
`SKIP_IMPORT=1 bash scripts/run_all.sh` skips the slow import when its cache exists.

Each R step runs through `run_capped.sh`, which limits memory (8 GB in `run_all.sh`; change it with `MEM_MAX`). It needs Linux with systemd. On other systems call `Rscript scripts/<name>.R` directly.

## 1. Import: `01_import.R primary`
- **Reads:** `data/raw/scopus-primary.csv`
- **Does:** converts the Scopus export to a bibliometrix data frame with `convert2df`. Nothing is filtered. It is slow, up to about 15 minutes.
- **Writes:** `results/cache/primary-raw.rds`

## 2. Curate: `02_curate.R`
- **Reads:** the imported records and `data/screening-labels.csv`
- **Does:** applies the rules in a fixed order. A record gets the first rule that excludes it, so the counts do not overlap:
  1. R1 duplicate (same EID, or same DOI and title)
  2. R2 document type other than article, conference paper or review
  3. R3 year outside 2017-2025
  4. R4 no skin term
  5. R5 no image term and no vision-model term
  6. R6 no computational term

  Manual labels override R4-R6. Corpus B is the part of corpus A that mentions mobile, edge or model-efficiency terms.
- **Writes:** `results/curation/` (decision per record, PRISMA counts) and the two corpora in `results/cache/`

## 3. Clean keywords: `03_thesaurus.R`, OpenRefine, `03b_import_openrefine.R`
- **Does:** `03_thesaurus.R` proposes groups of keyword variants. They were reviewed in OpenRefine 3.10.1 (1,019 operations). `03b` turns the reviewed table into the synonym list.
- **To repeat the manual part:** load `results/thesaurus/keywords-for-openrefine.csv` in OpenRefine and apply `openrefine-history.json` (Undo/Redo > Apply). The reviewed table is included, so this is optional. `openrefine_api.py` has the helper functions that were used to drive OpenRefine.
- **Writes:** `results/thesaurus/synonyms.txt` (772 groups) and `stopwords.txt` (38 terms)

## 4. Topics: `04_conceptual.R <corpus>` and `04b_factorial.R`
- **Does:** co-occurrence network, thematic map, thematic evolution (cuts at 2019 and 2022), factorial analysis and trend topics. Run it for `primary-curated` (corpus A) and `primary-edge` (corpus B).
- **Settings:** chosen by comparing algorithms and word counts in `04c_grid_thematic_map.R` and `04d_grid_thematic_evolution.R`. These two are optional and are not part of `run_all.sh`.
- **Writes:** `results/synthesis/<corpus>/` and the parameters in `results/synthesis/*-params.json`

## 5. Citations: `05_intellectual.R <corpus>` and `05b_cocitation_matrix.R`
- **Does:** merges spellings of the same reference (first author + year + first six title words), then computes the most cited references, RPYS, co-citation, historiograph and bibliographic coupling. The built-in `applyReferenceMatching` is not used because it attached wrong references in this corpus.
- **Check:** the script stops if fewer than 97 % of the documents that cite HAM10000 still cite it after merging.

## 6. Collaboration: `06_social.R primary-curated`
- **Does:** country and institution networks, documents and international share per country. Every country of a document gets one full credit.

## 7. External check: `07_openalex_check.py`
- **Does:** looks up the DOIs of corpus A in OpenAlex (no key needed) and compares years and citations with Scopus.
- **Writes:** `results/openalex/summary.json`

## 8. Reading list: `09_reading_list.R`
- **Does:** scores corpus B by the mean percentile of local citations, citations per year, coupling centrality and theme PageRank, and labels the coupling fronts. The final 20 papers were chosen by hand from the ranked candidates and a keyword search (`final-selection.csv`).

## 9. Figures: `08_figures.R`
- **Does:** draws the networks and diagrams. It runs after `09` because it uses the front labels.
- **Writes:** `figures/`

## Reproducibility notes
- Seeds are fixed: 42 for the samples, 1234 for layouts and clustering.
- R package versions are in `renv.lock`, Python packages in `requirements.txt`.
- OpenAlex is updated continuously, so step 7 gives slightly different counts on another day.

## 10. Website figures: `10_site_figures.sh`
- **Does:** converts the PDF and TikZ figures to PNG for the website. It needs `xelatex` and `pdftocairo`, and is not part of `run_all.sh`.
