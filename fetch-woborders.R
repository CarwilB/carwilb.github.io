# Pre-render script: pull recent woborders.blog posts into feed-pulls/ as
# YAML stubs for the Feed page.
#
# - One stub per RSS item, written as feed-pulls/rss-<date>-<slug>.yml.
# - Never overwrites an existing stub: new items are matched against the
#   rss-guid and path fields already present in feed-pulls/, so hand edits
#   to stubs are preserved.
# - Items whose URL is listed in data/feed_skips.yml are skipped; add a
#   woborders.blog URL there when the piece is cross-posted to carwil.net
#   as a full post.
# - Afterwards, sync_feed() refreshes thread/tag/month archive pages.
# - Network failures are non-fatal: the render continues with existing stubs.
#
# Registered under project: pre-render: in _quarto.yml.

proj <- commandArgs(trailingOnly = TRUE)[1]
if (is.na(proj) || !nzchar(proj)) proj <- "."
setwd(proj)

# slugify(), fm_value(), sync_feed(); no side effects when sourced
source("micro_new.R")

FEED_URL <- "https://woborders.blog/feed/"
SKIP_FILE <- "data/feed_skips.yml"

strip_html <- function(x) {
  txt <- xml2::xml_text(xml2::read_html(paste0("<body>", x, "</body>")))
  trimws(gsub("\\s+", " ", txt))
}

# Opening sentence(s) of the post, up to max_chars, as the dek.
dek <- function(txt, max_chars = 280) {
  parts <- strsplit(txt, "(?<=[.!?…]) ", perl = TRUE)[[1]]
  out <- ""
  for (p in parts) {
    cand <- if (nzchar(out)) paste(out, p) else p
    if (nchar(cand) > max_chars && nzchar(out)) break
    out <- cand
  }
  if (!nzchar(out)) out <- paste0(substr(txt, 1, max_chars), "…")
  out
}

yaml_escape <- function(x) paste0('"', gsub('"', '\\\\"', x), '"')

read_skips <- function(path) {
  if (!file.exists(path)) return(character())
  lines <- readLines(path, warn = FALSE)
  start <- grep("^skips:", lines)
  if (!length(start)) return(character())
  vals <- lines[seq(start[1] + 1, length(lines))]
  vals <- trimws(sub("^\\s*-\\s*", "", vals[grepl("^\\s*- ", vals)]))
  vals[nzchar(vals)]
}

# Identifiers (rss-guid and path values) already present in feed-pulls/,
# so the fetcher can recognize posts it has pulled (or the user has
# created a stub for) and leave them alone.
already_pulled <- function() {
  seen <- character()
  for (y in list.files("feed-pulls", pattern = "[.]yml$", full.names = TRUE)) {
    fm <- readLines(y, warn = FALSE)
    seen <- c(seen, fm_value(fm, "rss-guid"), fm_value(fm, "path"))
  }
  seen
}

fetch_items <- function(url) {
  tmp <- tempfile(fileext = ".xml")
  download.file(url, tmp, mode = "wb", quiet = TRUE)
  doc <- xml2::read_xml(tmp)
  unlink(tmp)
  lapply(xml2::xml_find_all(doc, "//item"), function(it) {
    imgs <- xml2::xml_attr(xml2::xml_find_all(
      it, "./*[local-name() = 'content' or local-name() = 'thumbnail']"), "url")
    imgs <- imgs[!is.na(imgs) & !grepl("gravatar", imgs)]
    # Jetpack's Photon CDN proxy (i0.wp.com) is unreliable in some
    # browsers; unwrap to the direct upload URL and drop sizing params.
    imgs <- sub("^https://i0[.]wp[.]com/", "https://", imgs)
    imgs <- sub("[?].*$", "", imgs)
    pub <- xml2::xml_text(xml2::xml_find_first(it, "pubDate"))
    list(
      title = trimws(xml2::xml_text(xml2::xml_find_first(it, "title"))),
      link = trimws(xml2::xml_text(xml2::xml_find_first(it, "link"))),
      guid = trimws(xml2::xml_text(xml2::xml_find_first(it, "guid"))),
      date = format(as.Date(pub, format = "%a, %d %b %Y %H:%M:%S"), "%Y-%m-%d"),
      description = dek(strip_html(xml2::xml_text(xml2::xml_find_first(it, "description")))),
      image = if (length(imgs)) imgs[1] else NULL,
      categories = xml2::xml_text(xml2::xml_find_all(it, "category"))
    )
  })
}

# Returns the written path, or NULL if nothing was written.
# Post thumbnails are stored locally, not hotlinked: download the image
# to images/posts/ (snake_case name from its basename) and return the
# site-root path. Falls back to the remote URL if the download fails.
local_image <- function(url) {
  if (is.null(url) || !grepl("^https?://", url)) return(url)
  url <- sub("[?].*$", "", url) # drop ?w=800-style sizing params
  base <- basename(url)
  ext <- tolower(tools::file_ext(base))
  name <- tolower(gsub("[^A-Za-z0-9]+", "_", tools::file_path_sans_ext(base)))
  name <- gsub("^_+|_+$", "", name)
  if (!nzchar(name) || !nzchar(ext)) return(url)
  dest <- file.path("images", "posts", paste0(name, ".", ext))
  ok <- tryCatch(
    {
      suppressWarnings(download.file(url, dest, mode = "wb", quiet = TRUE))
      file.exists(dest) && file.size(dest) > 1000
    },
    error = function(e) FALSE,
    warning = function(w) FALSE
  )
  if (ok) paste0("/", dest) else {
    message("fetch-woborders.R: image download failed, keeping remote: ", url)
    url
  }
}

write_stub <- function(it, existing) {
  it$image <- local_image(it$image)
  slug <- slugify(it$title)
  base <- paste0("rss-", it$date, "-", slug)
  path <- file.path("feed-pulls", paste0(base, ".yml"))
  n <- 1
  while (path %in% existing) {
    if (identical(fm_value(readLines(path, warn = FALSE), "rss-guid"), it$guid)) {
      return(NULL)
    }
    n <- n + 1
    path <- file.path("feed-pulls", paste0(base, "-", n, ".yml"))
  }
  lines <- c(
    "# Auto-generated from the woborders.blog RSS feed by fetch-woborders.R.",
    "# Hand edits are preserved: the fetcher matches on rss-guid and path,",
    "# so it never overwrites an existing stub.",
    paste0("rss-guid: ", it$guid),
    paste0("title: ", yaml_escape(it$title)),
    paste0("date: \"", it$date, "\""),
    "type: post",
    "kicker: Carwil without Borders",
    paste0("description: ", yaml_escape(it$description)),
    if (!is.null(it$image)) paste0("image: ", it$image),
    paste0("path: ", it$link),
    "subscribe: https://woborders.blog/2026/05/22/following-my-work-in-2026/",
    if (length(it$categories)) {
      paste0("categories: [", paste(it$categories, collapse = ", "), "]")
    }
  )
  writeLines(lines[!vapply(lines, is.null, logical(1))], path)
  message("fetch-woborders.R: pulled ", it$title)
  path
}

skips <- read_skips(SKIP_FILE)
pulled <- already_pulled()
existing <- list.files("feed-pulls", pattern = "[.]yml$", full.names = TRUE)

tryCatch(
  {
    for (it in fetch_items(FEED_URL)) {
      if (is.na(it$date)) next
      if (it$link %in% skips) {
        message("fetch-woborders.R: skipping cross-posted: ", it$title)
        next
      }
      if (it$link %in% pulled || it$guid %in% pulled) next
      written <- write_stub(it, existing)
      if (!is.null(written)) existing <- c(existing, written)
    }
  },
  error = function(e) {
    message(
      "fetch-woborders.R: could not fetch ", FEED_URL, " (",
      conditionMessage(e), "); keeping existing stubs"
    )
  }
)

# Create month pages / archive index for anything new, plus any
# thread/tag pages that are still missing.
sync_feed()
