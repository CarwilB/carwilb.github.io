# export-post-data.R — re-exports the three pipeline-derived tables this post
# reads, so it renders independently of the ice-detention targets pipeline:
#
#   data/facilities-fy25-26-wiki.rds   from target facilities_fy25_26_wiki
#   data/facilities-fy21-24-wiki.rds    from target facilities_fy21_24_wiki
#   data/first-day-canonical.rds        derived from facilities_daily_population
#                                       + detloc_lookup_full (as in the report)
#
# Run with the ice-detention renv library, e.g. via copy-data.sh in this
# directory (which activates renv and switches to the ice-detention root).

ice_dir <- path.expand(Sys.getenv("ICE_DETENTION_DIR", "~/Dropbox/R/ice-detention"))
# Run from this post directory (as copy-data.sh does): dest is its data/ folder,
# resolved before the setwd() into the ice-detention project root.
dest_dir <- file.path(getwd(), "data")
stopifnot(dir.exists(dest_dir))

setwd(ice_dir)
if (file.exists("renv/activate.R")) source("renv/activate.R")
library(targets)
library(dplyr)

saveRDS(tar_read_raw("facilities_fy25_26_wiki"), file.path(dest_dir, "facilities-fy25-26-wiki.rds"))
saveRDS(tar_read_raw("facilities_fy21_24_wiki"), file.path(dest_dir, "facilities-fy21-24-wiki.rds"))

# First day with detainees in DDP daily data, per canonical. Legacy codes are
# excluded so a revived facility is not dated by its predecessor's stray rows.
ddp_daily <- tar_read_raw("facilities_daily_population")
dl_full <- tar_read_raw("detloc_lookup_full")
first_day_can <- ddp_daily |>
  filter(n_detained > 0) |>
  summarise(first_day = min(date), .by = detention_facility_code) |>
  inner_join(
    dl_full |>
      filter(!is.na(canonical_id), !is.na(detloc),
             is.na(ddp_role) | ddp_role != "legacy") |>
      distinct(detloc, canonical_id),
    by = c("detention_facility_code" = "detloc")
  ) |>
  summarise(first_day = min(first_day), .by = canonical_id)
saveRDS(first_day_can, file.path(dest_dir, "first-day-canonical.rds"))

cat("Exported 3 RDS files to", dest_dir, "\n")
