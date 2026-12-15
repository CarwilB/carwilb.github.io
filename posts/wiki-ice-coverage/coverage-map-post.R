# coverage-map-post.R
# Adapted from ice-detention/coverage-map.R for use in the Quarto post.
# Reads data from local RDS/CSV files (copied by copy-data.sh) instead of
# the ice-detention project's data/ directory.
#
# Blue = live Wikipedia page (article, or a redirect that lands on real
# content); red = no usable page. Circle size encodes ADP. In the popup, the
# facility type is bold and colored with the facility-type palette from the
# main detention map.

library(dplyr)
library(readr)
library(purrr)
library(leaflet)
library(leaflet.extras)
library(scales)
library(htmltools)

source("add-carto-tiles.R")

# ── Load data from local files ───────────────────────────────────────────────

# One row per FY25-FY26 union facility: ADP, page status, facility type
wc <- readRDS("data/wiki-link-coverage-fy25-26.rds")

# Unified geocoded coordinates (Google Maps / Vera / Marshall Project)
geo_all <- read_csv("data/facilities-geocoded-all.csv", show_col_types = FALSE)

# ── Color palette: facility type (from facilities-map.R) ────────────────────

type_colors <- c(
  "Jail"                                    = "#377eb8",
  "Jail/Prison"                             = "#377eb8",
  "Private Migrant Detention Center"      = "#e41a1c",
  "Dedicated Migrant Detention Center"    = "#4daf4a",
  "ICE Migrant Detention Center"          = "#984ea3",
  "ICE Short-Term Migrant Detention Center" = "#ff7f00",
  "Family Detention Center"               = "#a65628",
  "Juvenile Detention Center"             = "#543005",
  "Federal Prison"                        = "#f781bf",
  "State Migrant Detention Center"        = "#e6ab02",
  "Military Detention Center"             = "#66c2a5",
  "Other"                                 = "#1b9e77"
)

# Coverage colors: blue = has a live page, red = no page
page_color    <- "#377eb8"
no_page_color <- "#e41a1c"

# ── Assemble map data ───────────────────────────────────────────────────────

map_df <- wc |>
  inner_join(geo_all |> select(canonical_id, lat, lon), by = "canonical_id") |>
  filter(!is.na(lat), !is.na(lon)) |>
  mutate(
    fill_color = if_else(has_page, page_color, no_page_color),
    radius = rescale(sqrt(adp), to = c(3, 25)),
    type_color = unname(type_colors[facility_type_wiki]),
    label = paste0(facility_name, " (", facility_city, ", ", facility_state, ")")
  )

# ── Popup HTML ──────────────────────────────────────────────────────────────

wiki_url <- function(title) {
  paste0("https://en.wikipedia.org/wiki/",
         URLencode(gsub(" ", "_", title), reserved = TRUE))
}

build_popup_html <- function(r) {
  # "Wikipedia Article:" line, shown when a live page exists. For redirects,
  # the target article is named and linked. Facilities without a page get a
  # subdued note (their circle is already red).
  wiki_line <- if (isTRUE(r$has_page)) {
    article <- if (!identical(r$page_status, "redirect") || is.na(r$redirect_target)) {
      r$link_target
    } else {
      r$redirect_target
    }
    sprintf('Wikipedia Article: <a href="%s" target="_blank"><b>%s</b></a>',
            wiki_url(article), htmlEscape(article))
  } else {
    '<span style="color:#999;">No Wikipedia article</span>'
  }

  sprintf(
    '<div style="min-width:260px; font-family:sans-serif; font-size:12px;">
     <b>%s</b><br>
     %s, %s<br>
     <b style="color:%s;">Type: %s</b><br>
     <b>ADP: %s</b><br>
     %s</div>',
    htmlEscape(r$facility_name),
    htmlEscape(r$facility_city), htmlEscape(r$facility_state),
    r$type_color, htmlEscape(r$facility_type_wiki),
    format(round(r$adp), big.mark = ","),
    wiki_line
  )
}

popup_html <- map_chr(seq_len(nrow(map_df)), \(i) {
  build_popup_html(as.list(map_df[i, ]))
})

# ── Build leaflet map ────────────────────────────────────────────────────────

has_page_lgl <- map_df$has_page

legend_types <- sort(setdiff(unique(map_df$facility_type_wiki), "Other"))
if ("Other" %in% unique(map_df$facility_type_wiki)) {
  legend_types <- c(legend_types, "Other")
}

coverage_map <- leaflet() |>
  fitBounds(lng1 = -125, lat1 = 17.5, lng2 = -65, lat2 = 49.5) |>
  addCartoTiles("CartoDB.Positron") |>
  addCircleMarkers(
    data = map_df[has_page_lgl, ],
    lng = ~lon, lat = ~lat,
    radius = ~radius,
    color = "#333",
    weight = 0.8,
    fillColor = ~fill_color,
    fillOpacity = 0.8,
    popup = popup_html[has_page_lgl],
    label = ~label,
    group = "Has Wikipedia page"
  ) |>
  addCircleMarkers(
    data = map_df[!has_page_lgl, ],
    lng = ~lon, lat = ~lat,
    radius = ~radius,
    color = "#666",
    weight = 0.5,
    fillColor = ~fill_color,
    fillOpacity = 0.6,
    popup = popup_html[!has_page_lgl],
    label = ~label,
    group = "No article"
  ) |>
  addLegend(
    position = "bottomright",
    colors = c(page_color, no_page_color),
    labels = c("Has Wikipedia page", "No article"),
    title = "Article coverage",
    opacity = 0.8
  ) |>
  addLegend(
    position = "bottomleft",
    colors = unname(type_colors[legend_types]),
    labels = legend_types,
    title = "Facility type<br>(popup text color)",
    opacity = 0.9
  ) |>
  addLayersControl(
    overlayGroups = c("Has Wikipedia page", "No article"),
    options = layersControlOptions(collapsed = FALSE)
  ) |>
  addSearchFeatures(
    targetGroups = c("Has Wikipedia page", "No article"),
    options = searchFeaturesOptions(
      zoom = 9,
      openPopup = TRUE,
      position = "topleft",
      hideMarkerOnCollapse = TRUE
    )
  )
