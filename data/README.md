# Data

The records come from Scopus, which does not allow redistribution. This folder holds what is needed to retrieve them again.

| File | Content |
|---|---|
| `query/scopus-primary.txt` | The exact query, ready to paste in Scopus > Advanced search |
| `query/term-provenance.csv` | Where each search term comes from (IEEE Taxonomy or free text) |
| `screening-labels.csv` | 81 manual ASReview labels: `EID`, `included` (1 = relevant, 0 = irrelevant) |
| `raw/scopus-primary.csv` | **Not included.** Put your own export here |

## How to get the export

1. Open Scopus > Advanced document search and paste `query/scopus-primary.txt`.
2. Select all results > Export > CSV.
3. Select the citation information, bibliographical information, abstract, author keywords and references.
4. Save the file as `data/raw/scopus-primary.csv`.

## Reference values

Scopus changes over time. Compare your export with these values, retrieved on **11 November 2026**:

| Value | Expected |
|---|---:|
| Results of the query | 9,541 |
| Records exported | 9,541 |
| Corpus A, after curation | 7,650 |
| Corpus B, edge focus | 1,492 |
| Distinct author keywords in corpus A | 10,639 |
| Documents of corpus A per year, 2017 to 2025 | 169, 244, 385, 453, 594, 774, 1,213, 1,575, 2,243 |
