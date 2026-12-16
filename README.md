# Mobile and edge AI for skin lesion analysis: a bibliometric study

Replication material for a bibliometric study of 7,650 Scopus papers (2017-2025).

**Website:** https://aleliuhin.github.io/skin-lesion-bibliometrics/

![Graphical abstract](graphical-abstract/graphical-abstract.png)

## Content

| Folder | Content |
|---|---|
| `data/` | Query, retrieval steps, reference values, screening labels |
| `scripts/` | R and Python scripts, [described step by step](scripts/README.md) |
| `results/` | Output tables and parameters |
| `figures/` | Generated figures |
| `graphical-abstract/` | Graphical abstract: TikZ source, PDF, SVG, PNG |
| `*.qmd` | Source of the Quarto website, built into `docs/` |

## Reproduce

Needs R 4.6, Python 3.12, about 8 GB of free memory and Scopus access.

```bash
# R packages
Rscript -e 'install.packages("renv"); renv::restore()'

# Python environment
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

# Put the Scopus export in data/raw/scopus-primary.csv (see data/README.md), then
bash scripts/run_all.sh

# Website only: works without Scopus access
quarto render
```

The Scopus records cannot be shared. The query, the expected counts and all aggregated results are included.

## Author

Artiom Leliuhin, West University of Timișoara
