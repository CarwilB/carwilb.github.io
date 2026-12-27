#!/bin/bash
# copy-data.sh
# Refreshes the data files needed to render the ice-private-detention post.
# Run from the post directory: posts/ice-private-detention/
#
# The static maps (map-us-fy25-26-private.png, map-geo-facilities.png,
# map-corecivic-facilities.png, map-lasalle-2024.png) and their -alt.txt
# companions are NOT copied here: the ice-detention map scripts deploy them
# automatically (deploy_ice_private_post() runs from each render_* function
# and from render_private_static_map()).
# Static files are copied from the ice-detention project at ~/Dropbox/R/ice-detention;
# the three pipeline-derived tables (the FY25-FY26 and FY21-FY24 wiki unions, and
# the DDP first-day-per-canonical table) are re-exported by export-post-data.R,
# which this script runs last.

SRC="$HOME/Dropbox/R/ice-detention/data"
DEST="$(dirname "$0")/data"

mkdir -p "$DEST"

cp "$SRC/facilities_panel.rds"              "$DEST/"
cp "$SRC/facilities_panel_interim.rds"      "$DEST/"
cp "$SRC/facility_roster.rds"               "$DEST/"
cp "$SRC/geo_facilities_10k_2025.rds"       "$DEST/"
cp "$SRC/corecivic_facilities_10k_2025.rds" "$DEST/"
cp "$SRC/lasalle/prea-facility-time-series.csv" "$DEST/"
cp "$SRC/expanded-map-export/expanded_panel.rds" "$DEST/expanded_panel.rds"
cp "$SRC/facilities_geocoded_all.csv"       "$DEST/"

echo "Copied 8 data files to $DEST/"
Rscript -e 'source("export-post-data.R")'
ls -lh "$DEST/"
