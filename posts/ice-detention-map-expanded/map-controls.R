# Shared interactive-map controls: collapsible legend + full-screen button.
#
# Sourced by the map scripts (facilities-map-post.R, coverage-map.R /
# coverage-map-post.R, and the private-operators map code) both in this
# project and in the quarto-website post directories, following the
# add-carto-tiles.R per-post-copy convention.
#
# add_collapsible_legend() is a drop-in replacement for leaflet::addLegend():
# same core arguments, rendered as a custom control whose title bar toggles
# the legend body (starts expanded; one click shrinks it to the title bar).
# Swatches render as circles to match the maps' circle markers.
#
# add_map_chrome() adds the full-screen toggle (leaflet.extras) and is the
# single place to add future shared controls.

.op_legend_css <- function() {
  "
.op-legend { background: rgba(255,255,255,0.92); border-radius: 4px;
  box-shadow: 0 1px 4px rgba(0,0,0,0.3); padding: 6px 10px;
  font-family: sans-serif; font-size: 12px; color: #333; max-width: 230px; }
.op-legend-title { font-weight: bold; cursor: pointer; user-select: none;
  white-space: nowrap; }
.op-legend-caret { display: inline-block; width: 11px; color: #666; }
.op-legend-body { margin-top: 4px; }
.op-legend-item { display: flex; align-items: center; margin: 2px 0;
  line-height: 1.25; }
.op-legend-swatch { display: inline-block; width: 13px; height: 13px;
  border-radius: 50%; margin-right: 6px; flex: none; }
.op-legend-collapsed .op-legend-body { display: none; }
.op-legend-collapsed { max-width: none; }
body.quarto-dark .op-legend, html[data-bs-theme='dark'] .op-legend {
  background: rgba(40,40,40,0.92); color: #ddd; }
"
}

#' Add a collapsible facility-type legend to a leaflet map
#'
#' Drop-in replacement for [leaflet::addLegend()] with a clickable title bar
#' that collapses/expands the legend body.
#'
#' @param map A leaflet map object.
#' @param colors,labels Character vectors of swatch colors and labels
#'   (same length).
#' @param title Legend title (plain text; HTML-escaped).
#' @param position Leaflet control position.
#' @param opacity Swatch opacity.
#' @param start_collapsed Render the legend collapsed initially?
#' @return The map with the legend control added.
add_collapsible_legend <- function(map, colors, labels, title,
                                   position = "bottomright", opacity = 0.9,
                                   start_collapsed = FALSE) {
  stopifnot(length(colors) == length(labels), length(colors) > 0)
  swatches <- vapply(seq_along(colors), function(i) {
    sprintf(
      paste0('<div class="op-legend-item">',
             '<span class="op-legend-swatch" style="background:%s;opacity:%s;"></span>',
             '<span>%s</span></div>'),
      colors[i], opacity, htmltools::htmlEscape(labels[i])
    )
  }, character(1))

  legend_id <- paste0("op-legend-", paste0(sample(letters, 8), collapse = ""))
  classes <- paste("op-legend",
                   if (isTRUE(start_collapsed)) "op-legend-collapsed" else NULL)
  html <- htmltools::tags$div(
    id = legend_id,
    class = classes,
    htmltools::tags$style(htmltools::HTML(.op_legend_css())),
    htmltools::tags$div(
      class = "op-legend-title",
      htmltools::tags$span(class = "op-legend-caret", "\u25BE"),
      htmltools::HTML(htmltools::htmlEscape(title))
    ),
    htmltools::tags$div(class = "op-legend-body",
                        htmltools::HTML(paste(swatches, collapse = "")))
  )

  htmlwidgets::onRender(
    leaflet::addControl(map, html = html, position = position),
    sprintf(
      "function(el, x) {
        var leg = el.querySelector('.op-legend#%s') || document.getElementById('%s');
        if (!leg) return;
        var title = leg.querySelector('.op-legend-title');
        if (!title) return;
        title.addEventListener('click', function() {
          leg.classList.toggle('op-legend-collapsed');
          var caret = leg.querySelector('.op-legend-caret');
          if (caret) {
            caret.textContent = leg.classList.contains('op-legend-collapsed') ? '\\u25B8' : '\\u25BE';
          }
        });
      }",
      legend_id, legend_id
    )
  )
}

#' Popup text color for a known operator
#'
#' Uses the private-operators palette reds (from `private_static_palette()`
#' in `static-facility-map.R`); smaller operators share the
#' "Other for-profit" shade.
#'
#' @param operator Operator name(s).
#' @return Hex color string(s).
operator_popup_color <- function(operator) {
  dplyr::case_when(
    operator == "GEO Group" ~ "#67000d",
    operator == "CoreCivic" ~ "#cb181d",
    operator == "LaSalle Corrections" ~ "#ef3b2c",
    TRUE ~ "#fb6a4a"
  )
}

#' Add shared map chrome (full-screen toggle) to a leaflet map
#'
#' Currently adds leaflet.extras' full-screen control. Requires the
#' `leaflet.extras` package; returns the map unchanged if it is unavailable.
#'
#' @param map A leaflet map object.
#' @param fullscreen_position Leaflet control position for the full-screen
#'   button (default stacks below the zoom control at top left).
#' @return The map with the full-screen control added.
add_map_chrome <- function(map, fullscreen_position = "topleft") {
  if (requireNamespace("leaflet.extras", quietly = TRUE)) {
    map <- leaflet.extras::addFullscreenControl(
      map, position = fullscreen_position
    )
  }
  map
}
