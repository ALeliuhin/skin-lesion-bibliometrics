#!/usr/bin/env bash
# Build the graphical abstract as PDF, SVG and PNG (needs xelatex, pdftocairo and the Lato font).
set -euo pipefail
cd "$(dirname "$0")"
xelatex -interaction=batchmode -halt-on-error graphical-abstract.tex > /dev/null
pdftocairo -svg graphical-abstract.pdf graphical-abstract.svg
pdftocairo -png -singlefile -scale-to-x 2560 -scale-to-y 1440 graphical-abstract.pdf graphical-abstract
rm -f graphical-abstract.{aux,log}
