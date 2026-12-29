#!/bin/bash
# copy-data.sh
# Refreshes the data files needed to render the ice-activations post.
# Run from the post directory: posts/ice-activations/
#
# Static files are copied from the ice-detention project at
# ~/Dropbox/R/ice-detention; the three pipeline-derived tables (the
# classified facility table, the per-facility list table, and the
# weekly-population-by-category data behind the chart) are re-exported by
# export-post-data.R, which this script runs last. The standalone chart PNG
# (activations_category_chart.png, with its alt-text companion) is written
# by the category-chart chunk in index.qmd at render time, alongside the
# copy the page displays; no link to the standalone file appears in the page.
#
# Note: the site uses freeze: auto, so a data refresh alone does not
# re-render the post. After running this script, touch index.qmd and
# quarto render posts/ice-activations.

SRC="$HOME/Dropbox/R/ice-detention/data"
DEST="$(dirname "$0")/data"

mkdir -p "$DEST"

cp "$SRC/facilities_panel.rds"         "$DEST/"
cp "$SRC/facilities_panel_interim.rds" "$DEST/"

echo "Copied 2 data files to $DEST/"
Rscript -e 'source("export-post-data.R")'
ls -lh "$DEST/" "$(dirname "$0")/activations_category_chart.png"
