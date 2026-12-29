# export-post-data.R — re-exports the pipeline-derived tables this post reads,
# so it renders independently of the ice-detention targets pipeline:
#
#   data/activations_fac.rds     the classified facility table (activation
#                                status, prior-use and population columns),
#                                plus each facility's ADP over the matched
#                                Oct 1 - Aug 5 windows of FY24 and FY26
#   data/activations_table.rds   the per-facility table behind the three lists
#                                (management, facility type, DDP weekly
#                                sparklines, Wikipedia and Detention Reports
#                                links)
#   data/activations_cat_daily.rds
#                                weekly-average daily population by activation
#                                category — the data the qmd's hidden
#                                category-chart chunk renders into the
#                                standalone PNG (which the chunk itself writes;
#                                this script does not)
#
# The derivation is the report's own code: this script purls
# facility-activations-2025.qmd inside the ice-detention project and sources
# it, so the staged tables stay in sync with the report. Sourcing also
# re-runs the report's stopifnot pins, so any data change that breaks the
# analysis fails loudly here rather than in a published post.
#
# Run with the ice-detention renv library, e.g. via copy-data.sh in this
# directory (which switches to the ice-detention root first).

ice_dir <- path.expand(Sys.getenv("ICE_DETENTION_DIR", "~/Dropbox/R/ice-detention"))
# Run from this post directory (as copy-data.sh does): dest is its data/
# folder, resolved before the setwd() into the ice-detention project root.
dest_dir <- file.path(getwd(), "data")
stopifnot(dir.exists(dest_dir))
post_dir <- getwd()

setwd(ice_dir)
if (file.exists("renv/activate.R")) source("renv/activate.R")
library(knitr)
library(dplyr)

cache_dir <- "data/cache/ice-activations"
dir.create(cache_dir, showWarnings = FALSE, recursive = TRUE)
purl_file <- file.path(cache_dir, paste0("purl-", format(Sys.Date(), "%Y%m%d"), ".R"))
knitr::purl("facility-activations-2025.qmd", output = purl_file,
            documentation = 0, quiet = TRUE)

log_file <- file.path(cache_dir, paste0("export-", format(Sys.time(), "%Y%m%d-%H%M"), ".log"))
capture.output(source(purl_file), file = log_file)
cat("Sourced the purl'd report; log at", log_file, "\n")

# Attach the matched-window ADPs the growth table cites (the same window
# objects the report computes), then export.
fac <- fac |>
  left_join(w24 |> select(canonical_id, adp24_w = adp_w), by = "canonical_id") |>
  left_join(w26 |> select(canonical_id, adp26_w = adp_w), by = "canonical_id")
saveRDS(fac, file.path(dest_dir, "activations_fac.rds"))
saveRDS(tbl, file.path(dest_dir, "activations_table.rds"))
saveRDS(cat_daily, file.path(dest_dir, "activations_cat_daily.rds"))
cat("Exported 3 RDS files to", dest_dir, "\n")
