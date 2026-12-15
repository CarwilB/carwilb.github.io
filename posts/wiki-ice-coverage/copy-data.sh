#!/bin/bash
# copy-data.sh
# Copies the data files needed to render the Wikipedia article coverage post.
# Run from the post directory: posts/wiki-ice-coverage/
#
# To regenerate the coverage table, run in the ice-detention project:
#   targets::tar_invalidate("wiki_link_coverage"); targets::tar_make(names = "wiki_link_coverage_file")
#
# Source: ice-detention project at ~/Dropbox/R/ice-detention

SRC="$HOME/Dropbox/R/ice-detention/data"
DEST="$(dirname "$0")/data"

mkdir -p "$DEST"

cp "$SRC/wiki-link-coverage-fy25-26.rds" "$DEST/"
cp "$SRC/facilities-geocoded-all.csv"    "$DEST/"

echo "Copied 2 data files to $DEST/"
ls -lh "$DEST/"
