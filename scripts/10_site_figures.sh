#!/usr/bin/env bash
# Convert the generated PDF and TikZ figures to PNG for the website (needs xelatex and pdftocairo).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p figures/site
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for f in figures/primary-*-{strategic,evolution,coupling,rpys}.tex; do
  n=$(basename "$f" .tex)
  cat > "$tmp/$n.tex" <<EOF
\\documentclass[border=4pt]{standalone}
\\usepackage{pgfplots}\\pgfplotsset{compat=1.18}
\\usetikzlibrary{arrows.meta,positioning}
\\definecolor{DiagramInk}{HTML}{162B40}\\definecolor{DiagramAccent}{HTML}{087F8C}\\definecolor{DiagramFill}{HTML}{EEF6F7}
\\setlength{\\linewidth}{8.2cm}\\setlength{\\columnwidth}{8.2cm}\\setlength{\\textwidth}{18cm}
\\begin{document}\\sffamily
\\input{$PWD/$f}
\\end{document}
EOF
  xelatex -interaction=batchmode -output-directory "$tmp" "$tmp/$n.tex" > /dev/null
  pdftocairo -png -r 200 -singlefile "$tmp/$n.pdf" "figures/site/$n"
done
for n in primary-curated-{cooccurrence-net,cocitation-net,country-net,historiograph,factorial-terms}; do
  pdftocairo -png -r 200 -singlefile "figures/$n.pdf" "figures/site/$n"
done
