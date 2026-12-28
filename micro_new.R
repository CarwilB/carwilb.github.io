# Create a new micro feed item (note, quote, or pull of a longer post).
#
# Full user guide: feed_guide() opens _drafts/feed-authoring-guide.html
# in the Viewer pane (parameter tables, templates, and where each existing
# feed item came from).
#
# Interactive use:
#   source("micro_new.R")
#   micro_new("note", "my-comment-slug", tags = c("bolivia", "open data"))
#   micro_new("quote", "reading-a-rivera", tags = "archives")
#   # Pull of an external post (e.g. woborders.blog):
#   micro_new("post", "icj-measures", tags = "icj", kicker = "Carwil without Borders",
#             title = "Post title as it should appear",
#             url = "https://woborders.blog/...", subscribe = "https://woborders.blog/subscribe/")
#   # Pull of a local carwil.net post: title/description/image are inherited
#   # from the post's front matter, so only pass file, date, tags, kicker:
#   micro_new("post", "naza", tags = c("film", "palestine"), file = "posts/naza.qmd")
#
# `discuss = "https://..."` adds a Discuss link (e.g. a Mastodon or
# Bluesky permalink where conversation about the item is happening) to
# any item type; pass a vector for more than one.
#
# Mastodon posting: micro_new(..., mastodon = TRUE) queues the item
# (`mastodon: queue`); mastodon_flush() posts every queued item to
# @Carwil@mastodon.online (needs MASTODON_POST_TOKEN in ~/.Renviron) and
# records the status URL back on the item. micro_toot(file) posts one
# item; micro_toot(file, dry_run = TRUE) previews the toot text.
#
# Every new item also gets its thread/tag/month archive pages and the
# archive index refreshed via sync_feed().
#
# Terminal use:
#   Rscript micro_new.R note my-comment-slug bolivia,open data

`%||%` <- function(a, b) if (is.null(a)) b else a

slugify <- function(x) {
  x <- tolower(x)
  # Fold accented letters first (Musée -> musee), so slugs stay stable
  # for tags carrying diacritics.
  x <- chartr("àáâäãåéèêëíìîïóôöõøúùûüçñýÿ", "aaaaaaeeeeiiiioooooouuuucnyy", x)
  x <- gsub("[^a-z0-9]+", "-", x)
  gsub("^-+|-+$", "", x)
}

micro_new <- function(type = c("note", "quote", "post"),
                      slug = NULL,
                      date = Sys.Date(),
                      tags = character(),
                      time = NULL,
                      title = NULL,
                      kicker = NULL,
                      url = NULL,
                      file = NULL,
                      subscribe = NULL,
                      thread = NULL,
                      image = NULL,
                      description = NULL,
                      discuss = NULL,
                      mastodon = FALSE) {
  type <- match.arg(type)
  date_chr <- format(as.Date(date), "%Y-%m-%d")
  if (is.null(slug)) slug <- paste0(type, "-", gsub("-", "", date_chr))
  slug <- tolower(gsub("[^A-Za-z0-9]+", "-", trimws(slug)))
  slug <- gsub("^-+|-+$", "", slug)

  categories <- if (length(tags)) {
    paste0("categories: [", paste(tags, collapse = ", "), "]")
  }
  thread_line <- if (!is.null(thread)) paste0("thread: ", thread)
  discuss_line <- if (!is.null(discuss)) {
    vals <- paste0('"', discuss, '"')
    if (length(discuss) == 1) paste0("discuss: ", vals)
    else paste0("discuss: [", paste(vals, collapse = ", "), "]")
  }
  # Micro items need a title to be included in the listing's RSS feed;
  # it is generated from the slug (edit freely) and hidden on the page.
  title_line <- paste0('title: "', tools::toTitleCase(gsub("-", " ", slug)), '"')

  if (type == "post") {
    path <- file.path("feed-pulls", paste0(date_chr, "-", slug, ".yml"))
    if (!is.null(file)) {
      # Local pull: inherit title/description/image from the post itself.
      lines <- c(
        "# A pull of a longer post on carwil.net: title, description, and image",
        "# are inherited from the post's front matter; fields here override it.",
        paste0("date: \"", date_chr, "\""),
        "type: post",
        paste0("kicker: ", kicker %||% "Carwil.net"),
        paste0("path: ../", file),
        categories,
        thread_line,
        discuss_line
      )
    } else {
      lines <- c(
        "# A pull of a post elsewhere (e.g. woborders.blog).",
        paste0("title: ", title %||% paste("Untitled", slug)),
        paste0("date: \"", date_chr, "\""),
        "type: post",
        paste0("kicker: ", kicker %||% "Carwil.net"),
        paste0("description: ", description %||% "One-sentence synopsis of the post."),
        paste0("image: ", image %||% "/images/"),
        paste0("path: ", url %||% "https://"),
        if (!is.null(subscribe)) paste0("subscribe: ", subscribe),
        categories,
        thread_line,
        discuss_line,
        if (mastodon) "mastodon: queue"
      )
    }
    writeLines(lines[!vapply(lines, is.null, logical(1))], path)
  } else {
    path <- file.path("micro", paste0(date_chr, "-", slug, ".qmd"))
    if (type == "note") {
      body <- c(
        "",
        "Write the comment here. The first paragraph appears in full on the",
        "feed page; if the note runs longer, the feed shows a",
        "'Continue reading' link to this page."
      )
    } else {
      body <- c(
        "",
        "Optional one-paragraph introduction to the quotation.",
        "",
        "(The quote itself lives in the `quote:` front matter field below.)"
      )
    }
    front <- c(
      "---",
      paste0("date: \"", date_chr, "\""),
      title_line,
      paste0("type: ", type),
      if (!is.null(time)) paste0("time: \"", time, "\""),
      categories,
      thread_line,
      discuss_line,
      if (mastodon) "mastodon: queue",
      if (type == "quote") c(
        "quote: |",
        "  Paste the quotation here. Markdown is allowed, including **bold**.",
        "source-title: \"[Article title](https://...)\"  # or \"**Book Title**\"",
        "source-author: ",
        "source-outlet: ",
        "date-read: ",
        "context-url:   # optional; a #:~:text= fragment is auto-appended to highlight the quote"
      ),
      "---"
    )
    writeLines(c(front, body), path)
  }

  sync_feed()
  message("Created ", path)
  if (interactive()) file.edit(path)
  invisible(path)
}

# ---- Mastodon thread import -------------------------------------------------

decode_entities <- function(x) {
  x <- gsub("&apos;|&#0*39;", "'", x)
  x <- gsub("&quot;", '"', x)
  x <- gsub("&lt;", "<", x)
  x <- gsub("&gt;", ">", x)
  x <- gsub("&nbsp;", " ", x)
  x <- gsub("&hellip;|&mldr;", "\u2026", x)
  x <- gsub("&rsquo;|&#0*8217;", "\u2019", x)
  x <- gsub("&lsquo;|&#0*8216;", "\u2018", x)
  x <- gsub("&ldquo;|&#0*8220;", "\u201c", x)
  x <- gsub("&rdquo;|&#0*8221;", "\u201d", x)
  x <- gsub("&ndash;|&#0*8211;", "\u2013", x)
  x <- gsub("&mdash;|&#0*8212;", "\u2014", x)
  # &amp; last, then any numeric entities still standing
  x <- gsub("&amp;", "&", x)
  if (grepl("&#[0-9]+;", x)) {
    m <- regmatches(x, gregexpr("&#([0-9]+);", x))[[1]]
    repl <- intToUtf8(as.integer(sub("^&#0*|;$", "", m)), multiple = TRUE)
    for (i in seq_along(m)) x <- gsub(m[i], repl[i], x, fixed = TRUE)
  }
  x
}

# Minimal HTML-to-markdown conversion for Mastodon status content:
# hashtag/mention links become plain text, other links [text](href),
# paragraphs separated by blank lines.
html_to_md <- function(html) {
  x <- gsub('<a[^>]*class="[^"]*mention[^"]*"[^>]*>(.*?)</a>', "\\1", html, perl = TRUE)
  x <- gsub('<a[^>]*href="([^"]*)"[^>]*>(.*?)</a>', "[\\2](\\1)", x, perl = TRUE)
  x <- gsub("<br\\s*/?>", "  \n", x)
  x <- gsub("</p>\\s*<p>", "\n\n", x)
  x <- gsub("<(b|strong)>(.*?)</\\1>", "**\\2**", x, perl = TRUE)
  x <- gsub("<(i|em)>(.*?)</\\1>", "*\\2*", x, perl = TRUE)
  x <- gsub("<[^>]+>", "", x)
  trimws(decode_entities(x))
}

# Import a Mastodon thread (a post plus its self-replies) as a single
# micro note. Images posted in the thread are downloaded to images/micro/
# and embedded in markdown with their alt text; the full thread text is
# also written to the item's description, so the feed shows the complete
# thread (first image floated alongside) with no "Continue reading" jump.
# The first post's URL is used as the item's Discuss link, since the
# conversation lives on Mastodon.
#
#   source("micro_new.R")
#   mastodon_thread("https://mastodon.online/@Carwil/<id>",
#                   slug = "waymo-transit-lane", tags = c("transit"))
mastodon_thread <- function(status_url,
                            slug = NULL,
                            tags = character(),
                            title = NULL,
                            thread = NULL,
                            discuss = TRUE) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("mastodon_thread() needs the jsonlite package")
  }
  m <- regmatches(
    status_url,
    regexec("^https?://([^/]+)/@[^/]+/([0-9]+)/?$", status_url)
  )[[1]]
  if (length(m) != 3) {
    stop("Pass the URL of a Mastodon post: https://<instance>/@<user>/<id>")
  }
  api <- paste0("https://", m[2], "/api/v1/statuses/", m[3])
  get_json <- function(u) {
    tmp <- tempfile()
    download.file(u, tmp, quiet = TRUE)
    on.exit(unlink(tmp), add = TRUE)
    jsonlite::fromJSON(tmp, simplifyVector = FALSE)
  }
  root <- get_json(api)
  ctx <- get_json(paste0(api, "/context"))
  own <- Filter(function(s) {
    s$account$id == root$account$id && is.null(s$reblog)
  }, ctx$descendants)
  # Follow the chain of self-replies from the root (other people's
  # replies in between are ignored).
  posts <- list(root)
  repeat {
    nxt <- Filter(
      function(s) identical(s$in_reply_to_id, posts[[length(posts)]]$id),
      own
    )
    if (!length(nxt)) break
    posts <- c(posts, nxt[1])
  }

  # The post was written at the UTC timestamp; record the local date/time.
  tz <- Sys.timezone()
  if (is.na(tz) || !nzchar(tz)) tz <- "UTC"
  ts <- as.POSIXct(sub("\\.[0-9]+Z$", "Z", root$created_at),
                   tz = "UTC", format = "%Y-%m-%dT%H:%M:%SZ")
  date_chr <- format(ts, "%Y-%m-%d", tz = tz)
  time_chr <- tolower(format(ts, "%I:%M %p", tz = tz))

  if (is.null(slug)) {
    first <- trimws(gsub("<[^>]+>", " ", root$content))
    slug <- slugify(substr(gsub("\\s+", " ", first), 1, 40))
  }
  slug <- slugify(slug)
  title_val <- title %||% tools::toTitleCase(gsub("-", " ", slug))
  categories <- if (length(tags)) {
    paste0("categories: [", paste(tags, collapse = ", "), "]")
  }

  # Download the thread's images; collect each post as markdown, keeping
  # text and images separate: the page body embeds everything, while the
  # feed description holds the text only — the template floats the first
  # image beside it.
  img_dir <- file.path("images", "micro")
  text_blocks <- character()
  body_blocks <- character()
  n_img <- 0
  first_img <- NULL
  first_alt <- NULL
  for (s in posts) {
    txt <- html_to_md(s$content)
    imgs <- character()
    for (a in s$media_attachments) {
      if (!identical(a$type, "image")) next
      ext <- tolower(tools::file_ext(a$url))
      if (!nzchar(ext)) ext <- "png"
      n_img <- n_img + 1
      dest <- file.path(img_dir, paste0(date_chr, "-", slug, "-", n_img, ".", ext))
      dir.create(img_dir, showWarnings = FALSE, recursive = TRUE)
      download.file(a$url, dest, mode = "wb", quiet = TRUE)
      # Keep the first line of the alt text; Mastodon alt fields sometimes
      # carry whole quoted captions after a blank line.
      alt <- if (is.null(a$description)) "" else trimws(strsplit(a$description, "\n+")[[1]][1])
      alt <- trimws(gsub("\\s+", " ", alt))
      alt <- gsub('"', "'", alt)
      # fig-alt keeps the alt text on the <img>; an empty caption avoids
      # the visible figure caption Quarto would otherwise generate.
      imgs <- c(imgs, paste0("![](/images/micro/", basename(dest), "){fig-alt=\"", alt, "\"}"))
      if (is.null(first_img)) {
        first_img <- paste0("/images/micro/", basename(dest))
        first_alt <- alt
      }
    }
    text_blocks <- c(text_blocks, txt)
    body_blocks <- c(body_blocks, paste(c(txt, imgs), collapse = "\n\n"))
  }
  text_body <- paste(text_blocks, collapse = "\n\n")
  body <- paste(body_blocks, collapse = "\n\n")

  path <- file.path("micro", paste0(date_chr, "-", slug, ".qmd"))
  front <- c(
    "---",
    paste0('date: "', date_chr, '"'),
    paste0('title: "', title_val, '"'),
    "type: note",
    paste0('time: "', time_chr, '"'),
    categories,
    if (!is.null(thread)) paste0("thread: ", thread),
    # Full text as the description, so the feed page shows the whole
    # thread (first image floated alongside) instead of one paragraph
    # followed by a "Continue reading" jump.
    c("description: |", paste0("  ", unlist(strsplit(text_body, "\n")))),
    if (!is.null(first_img)) paste0("image: ", first_img),
    if (!is.null(first_alt)) paste0('image-alt: "', first_alt, '"'),
    "continue: false",
    if (isTRUE(discuss)) paste0('discuss: "', root$url, '"'),
    "---",
    "",
    body
  )
  writeLines(front, path)
  sync_feed()
  message("Imported ", length(posts), "-post thread as ", path)
  if (interactive()) file.edit(path)
  invisible(path)
}

# ---- Bluesky thread import ---------------------------------------------------

# Apply Bluesky facets to post text and return markdown. Facet indexes are
# UTF-8 BYTE offsets into the raw text, so the splice is done on raw bytes;
# facets are applied back-to-front so earlier offsets stay valid. Link
# facets become [text](uri); mentions and hashtags stay plain text.
facet_md <- function(text, facets) {
  b <- charToRaw(text)
  if (length(facets)) {
    ord <- order(sapply(facets, function(f) f$index$byteStart), decreasing = TRUE)
    for (f in facets[ord]) {
      st <- f$index$byteStart + 1
      en <- f$index$byteEnd
      seg <- rawToChar(b[st:en])
      Encoding(seg) <- "UTF-8"
      repl <- seg
      for (ft in f$features) {
        typ <- ft[["$type"]]
        if (!is.null(ft$uri) && !is.null(typ) && grepl("#link$", typ)) {
          repl <- paste0("[", seg, "](", ft$uri, ")")
          break
        }
      }
      b <- c(b[seq_len(st - 1)], charToRaw(repl),
             if (en < length(b)) b[(en + 1):length(b)])
    }
    text <- rawToChar(b)
    Encoding(text) <- "UTF-8"
  }
  trimws(text)
}

# CDN URL for an image blob (getPostThread returns the blob ref, not a URL).
bsky_blob_url <- function(did, blob) {
  ext <- switch(blob$mimeType,
                "image/jpeg" = "jpeg", "image/png" = "png",
                "image/webp" = "webp", "image/gif" = "gif", "jpeg")
  paste0("https://cdn.bsky.app/img/feed_fullsize/plain/", did, "/", blob$ref[["$link"]], "@", ext)
}

# Import a Bluesky thread (a post plus its self-replies) as a single micro
# note, mirroring mastodon_thread(): images download to images/micro/ and are
# embedded with fig-alt (first line of the alt field), link facets become
# markdown links while mentions/hashtags stay plain text, external-card
# embeds become markdown links, quoted-post embeds become blockquotes, and
# the first post's URL is used as the Discuss link. Full text goes in the
# description (direct-to-feed) with the first image floated alongside.
#
#   source("micro_new.R")
#   bluesky_thread("https://bsky.app/profile/carwil.bsky.social/post/<id>",
#                  slug = "some-slug", tags = c("media-and-technology"))
bluesky_thread <- function(post_url,
                           slug = NULL,
                           tags = character(),
                           title = NULL,
                           thread = NULL,
                           discuss = TRUE) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("bluesky_thread() needs the jsonlite package")
  }
  m <- regmatches(
    post_url,
    regexec("^https://bsky\\.app/profile/([^/]+)/post/([a-z0-9]+)/?$", post_url)
  )[[1]]
  if (length(m) != 3) {
    stop("Pass the URL of a Bluesky post: https://bsky.app/profile/<handle>/post/<id>")
  }
  handle <- m[2]
  post_id <- m[3]
  get_json <- function(u) {
    tmp <- tempfile()
    download.file(u, tmp, quiet = TRUE)
    on.exit(unlink(tmp), add = TRUE)
    jsonlite::fromJSON(tmp, simplifyVector = FALSE)
  }
  did <- get_json(paste0(
    "https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=",
    handle))$did
  thr <- get_json(paste0(
    "https://public.api.bsky.app/xrpc/app.bsky.feed.getPostThread?uri=",
    utils::URLencode(paste0("at://", did, "/app.bsky.feed.post/", post_id))))
  thr <- thr$thread
  root_did <- thr$post$author$did

  # Follow the chain of self-replies from the root (other people's replies
  # in between are ignored).
  node <- thr
  posts <- list(node$post)
  repeat {
    # Reply elements are thread views; the post view sits at $post.
    kids <- Filter(function(t) {
      identical(t$post$author$did, root_did) &&
        identical(t$post$record$reply$parent$uri, node$post$uri)
    }, node$replies %||% list())
    if (!length(kids)) break
    node <- kids[[1]]
    posts <- c(posts, list(node$post))
  }

  # The post was written at the UTC timestamp; record the local date/time.
  tz <- Sys.timezone()
  if (is.na(tz) || !nzchar(tz)) tz <- "UTC"
  ts <- as.POSIXct(sub("\\.[0-9]+Z$", "Z", thr$post$record$createdAt),
                   tz = "UTC", format = "%Y-%m-%dT%H:%M:%SZ")
  date_chr <- format(ts, "%Y-%m-%d", tz = tz)
  time_chr <- tolower(format(ts, "%I:%M %p", tz = tz))

  if (is.null(slug)) {
    first <- trimws(gsub("\\s+", " ", thr$post$record$text))
    slug <- slugify(substr(first, 1, 40))
  }
  slug <- slugify(slug)
  title_val <- title %||% tools::toTitleCase(gsub("-", " ", slug))
  categories <- if (length(tags)) {
    paste0("categories: [", paste(tags, collapse = ", "), "]")
  }

  # Download the thread's images; collect each post as markdown, keeping
  # text and images separate: the page body embeds everything, while the
  # feed description holds the text only — the template floats the first
  # image beside it.
  img_dir <- file.path("images", "micro")
  text_blocks <- character()
  body_blocks <- character()
  n_img <- 0
  first_img <- NULL
  first_alt <- NULL
  for (p in posts) {
    r <- p$record
    txt <- facet_md(r$text, r$facets)
    extras <- character()
    imgs <- character()
    e <- r$embed
    if (!is.null(e)) {
      img_list <- e$images
      if (is.null(img_list) && !is.null(e$media)) img_list <- e$media$images
      for (im in img_list %||% list()) {
        alt <- if (is.null(im$alt)) "" else trimws(strsplit(im$alt, "\n+")[[1]][1])
        alt <- trimws(gsub("\\s+", " ", alt))
        alt <- gsub('"', "'", alt)
        url <- if (!is.null(im$fullsize)) im$fullsize else
          bsky_blob_url(p$author$did, im$image)
        ext <- tolower(tools::file_ext(url))
        if (!nzchar(ext)) {
          ext <- switch(im$image$mimeType,
                        "image/png" = "png", "image/webp" = "webp",
                        "image/gif" = "gif", "jpg")
        }
        n_img <- n_img + 1
        dest <- file.path(img_dir, paste0(date_chr, "-", slug, "-", n_img, ".", ext))
        dir.create(img_dir, showWarnings = FALSE, recursive = TRUE)
        download.file(url, dest, mode = "wb", quiet = TRUE)
        imgs <- c(imgs, paste0("![](/images/micro/", basename(dest),
                               "){fig-alt=\"", alt, "\"}"))
        if (is.null(first_img)) {
          first_img <- paste0("/images/micro/", basename(dest))
          first_alt <- alt
        }
      }
      if (!is.null(e$external)) {
        x <- e$external
        extras <- c(extras, if (is.null(x$title) || !nzchar(x$title)) x$uri else
          paste0("[", x$title, "](", x$uri, ")"))
      }
      if (identical(e[["$type"]], "app.bsky.embed.record")) {
        q <- e$record$record
        qtxt <- if (!is.null(q$text)) q$text else q$value$text
        extras <- c(extras, paste0("> Quoting @", q$author$handle, ": ", trimws(qtxt)))
      }
    }
    text_blocks <- c(text_blocks, txt, extras)
    body_blocks <- c(body_blocks, paste(c(txt, extras, imgs), collapse = "\n\n"))
  }
  text_body <- paste(text_blocks, collapse = "\n\n")
  body <- paste(body_blocks, collapse = "\n\n")

  path <- file.path("micro", paste0(date_chr, "-", slug, ".qmd"))
  front <- c(
    "---",
    paste0('date: "', date_chr, '"'),
    paste0('title: "', title_val, '"'),
    "type: note",
    paste0('time: "', time_chr, '"'),
    categories,
    if (!is.null(thread)) paste0("thread: ", thread),
    c("description: |", paste0("  ", unlist(strsplit(text_body, "\n")))),
    if (!is.null(first_img)) paste0("image: ", first_img),
    if (!is.null(first_alt)) paste0('image-alt: "', first_alt, '"'),
    "continue: false",
    if (isTRUE(discuss)) {
      paste0('discuss: "https://bsky.app/profile/', handle, "/post/", post_id, '"')
    },
    "---",
    "",
    body
  )
  writeLines(front, path)
  sync_feed()
  message("Imported ", length(posts), "-post thread as ", path)
  if (interactive()) file.edit(path)
  invisible(path)
}

# ---- Mastodon posting ----------------------------------------------------------
#
# Post a micro item to Mastodon (mastodon.online, @Carwil) and record the
# status URL back into the item. Posting needs a write-scoped app token in
# ~/.Renviron as MASTODON_POST_TOKEN (MASTODON_TOKEN stays read-only).
#
# Queue workflow:
#   micro_new("note", "my-slug", tags = "transit", mastodon = TRUE)
#     ...edit the note; then:
#   mastodon_flush()                 # posts every item still marked
#                                    # `mastodon: queue`
# or post one item directly:
#   micro_toot("micro/2026-12-27-my-slug.qmd")
#   micro_toot("my-slug", dry_run = TRUE)   # preview the toot text
#
# On posting, the item gets `mastodon: <status-url>`; if it has no
# `discuss:` yet, the status URL becomes its Discuss link. Text is taken
# from the item's `description:` when present (direct-to-feed items),
# otherwise from the body; markdown is converted to plain text and items
# over ~300 chars (per toot, URLs count as 23) are posted as a
# self-reply thread. Images come from
# `image:`/`image2:` front matter AND any image embedded in the body,
# uploaded as media (max 4 per status, spread across the thread) with
# alt text from image-alt:, `alt-file="..."`, `fig-alt="..."`, the
# ![bracket alt], or the image's sidecar <stem>-alt.txt file (see
# alt-file.lua). The item's tags
# are appended as hashtags (spaces removed; `hashtags = FALSE` to skip).
# Echoing: your Mastodon->Bluesky bridge echoes posts unless the text
# contains «, so `echo = FALSE` adds one to suppress the echo.

MASTODON_INSTANCE <- "https://mastodon.online"
SITE_BASE <- "https://carwil.net"

mastodon_write_token <- function() {
  tok <- Sys.getenv("MASTODON_POST_TOKEN")
  if (!nzchar(tok)) {
    stop("No Mastodon posting token. Create an app with read+write scope ",
         "at https://mastodon.online/settings/applications/new and store ",
         "the token in ~/.Renviron as MASTODON_POST_TOKEN.")
  }
  tok
}

mastodon_call <- function(path, method = "GET", token = NULL,
                          form = NULL, multipart = NULL) {
  req <- httr2::request(paste0(MASTODON_INSTANCE, path)) |>
    httr2::req_method(method)
  if (!is.null(token)) {
    req <- httr2::req_headers(req, Authorization = paste("Bearer", token))
  }
  if (!is.null(form)) req <- do.call(httr2::req_body_form, c(list(req), form))
  if (!is.null(multipart)) {
    req <- do.call(httr2::req_body_multipart, c(list(req), multipart))
  }
  httr2::resp_body_json(httr2::req_perform(req))
}

# Mastodon counts a URL as 23 characters no matter its length; approximate
# that for splitting so links don't eat a whole toot's budget.
toot_nchar <- function(x) {
  nchar(gsub("https?://[^\\s)]+", strrep("x", 23), x, perl = TRUE))
}

# Markdown -> plain text for a toot: image embeds drop out (attached as
# media instead), [text](url) becomes "text (url)" (or just the URL when
# the text is the URL), {attrs} and emphasis marks are stripped,
# hashtags/mentions stay as typed.
md_to_toot <- function(md) {
  x <- md
  x <- gsub("(?m)^\\s*:::.*$", "", x, perl = TRUE)  # fenced-div markers
  x <- gsub("<br\\s*/?>", "\n\n", x, ignore.case = TRUE)  # line breaks
  x <- gsub("!\\[[^\\]]*\\]\\([^)]*\\)(\\{[^}]*\\})?", "", x, perl = TRUE)  # images
  x <- gsub("(?m)^\\s*/images/\\S+\\s*$", "", x, perl = TRUE)               # bare paths
  x <- gsub("<(https?://[^>]+)>", "\\1", x)                                  # autolinks
  x <- gsub("\\{\\.[a-zA-Z-]+[^}]*\\}", "", x)                               # {.attr}
  links <- regmatches(x, gregexpr("\\[[^\\]]+\\]\\([^)\\s]+\\)", x, perl = TRUE))[[1]]
  for (h in links) {
    t <- sub("^\\[([^\\]]+)\\].*$", "\\1", h, perl = TRUE)
    u <- sub("^\\[[^\\]]+\\]\\(([^)\\s]+)\\)$", "\\1", h, perl = TRUE)
    # Site-relative links must be absolute in a toot.
    if (grepl("^/", u)) u <- paste0(SITE_BASE, u)
    repl <- if (trimws(t) == trimws(u)) u else paste0(t, " (", u, ")")
    x <- sub(h, repl, x, fixed = TRUE)
  }
  x <- gsub("\\[([^\\]]+)\\](?!\\()", "\\1", x, perl = TRUE)  # leftover [text]
  x <- gsub("(?m)^#{1,6} +", "", x, perl = TRUE)              # headings
  x <- gsub("(?m)^> ?", "", x, perl = TRUE)                   # blockquotes
  x <- gsub("\\*\\*|__", "", x)
  x <- gsub("(?<!\\*)\\*(?!\\*)", "", x, perl = TRUE)
  x <- gsub("`", "", x, fixed = TRUE)
  x <- gsub("[ \t]+\n", "\n", x)
  x <- gsub("\n{3,}", "\n\n", x)
  trimws(x)
}

# Split toot text into chunks under `limit` chars (URLs counted as 23):
# first at paragraph boundaries, then sentences, then word wraps.
toot_split <- function(text, limit = 475) {
  paras <- trimws(unlist(strsplit(text, "\n[ \t]*\n+")))
  paras <- paras[nzchar(paras)]
  pieces <- unlist(lapply(paras, function(p) {
    if (toot_nchar(p) <= limit) return(p)
    sents <- regmatches(p, gregexpr(
      "[^.!?]+[.!?]+[\"”’')]*\\s*|[^.!?]+$", p, perl = TRUE))[[1]]
    sents <- if (!length(sents) || all(!nzchar(trimws(sents)))) p else trimws(sents)
    out <- character()
    for (s in sents[nzchar(sents)]) {
      if (toot_nchar(s) <= limit) {
        out <- c(out, s)
        next
      }
      words <- strsplit(s, "\\s+")[[1]]
      cur <- ""
      for (w in words) {
        cand <- if (!nzchar(cur)) w else paste(cur, w)
        if (toot_nchar(cand) <= limit || !nzchar(cur)) cur <- cand else {
          out <- c(out, cur)
          cur <- w
        }
      }
      if (nzchar(cur)) out <- c(out, cur)
    }
    out
  }))
  chunks <- character()
  cur <- character()
  for (p in pieces) {
    trial <- c(cur, p)
    if (toot_nchar(paste(trial, collapse = "\n\n")) <= limit) {
      cur <- trial
    } else {
      if (length(cur)) chunks <- c(chunks, paste(cur, collapse = "\n\n"))
      cur <- p
    }
  }
  if (length(cur)) chunks <- c(chunks, paste(cur, collapse = "\n\n"))
  chunks
}

# Low-level poster: text -> one status, or a self-reply thread when the
# text needs several. `images` are uploaded to /api/v2/media first (alt
# text from `alts`) and spread across the thread, max 4 per status.
# Returns the root status (its $url is the thread's public permalink).
# Upload images to Mastodon (/api/v2/media) with alt text; returns media
# ids. Mastodon's alt-text limit is 1500 characters: longer alt is cut at
# the last sentence boundary before 1400.
mastodon_upload <- function(images, alts, token) {
  ids <- character()
  for (i in seq_along(images)) {
    mp <- list(file = curl::form_file(images[i]))
    alt <- if (i <= length(alts) && !is.na(alts[i]) && nzchar(alts[i])) alts[i] else ""
    if (nchar(alt) > 1400) {
      cut <- substr(alt, 1, 1400)
      m <- gregexpr("[.!?][]\"')]* ", cut)[[1]]
      ends <- m[m > 0] + attr(m, "match.length") - 1
      alt <- if (length(ends) && max(ends) > 200) {
        substr(cut, 1, max(ends))
      } else {
        paste0(cut, "…")
      }
    }
    if (nzchar(alt)) mp$description <- alt
    m <- mastodon_call("/api/v2/media", "POST", token, multipart = mp)
    ids <- c(ids, m$id)
    Sys.sleep(1)  # v2 media processes asynchronously; give it a moment
  }
  ids
}

# Lay out toot units from blocks. A block (list(text=, ids=, attach=))
# becomes one or more toots; its media rides on the first ("first") or
# last ("last") toot of the block, max 4 per toot (Mastodon's maximum).
# `limit` is the per-toot character budget (URLs count as 23); 300 keeps
# the Mastodon->Bluesky echo clean. Numbering (~8 chars) fits inside it.
toot_plan <- function(blocks, number = TRUE, limit = 300) {
  limit <- if (number) limit - 8 else limit
  units <- list()
  for (b in blocks) {
    chs <- if (nzchar(trimws(b$text %||% ""))) {
      toot_split(b$text, limit = limit)
    } else ""
    chs <- if (length(chs)) chs else ""
    # $tail (e.g. appended hashtags) rides on the block's last toot,
    # added after chunking so it may exceed the soft limit.
    if (!is.null(b$tail) && nzchar(b$tail) && length(chs)) {
      chs[length(chs)] <- paste0(chs[length(chs)], b$tail)
    }
    # Media tokens: real ids once uploaded; file-name labels before that
    # (dry-run previews), distributed by the same walk either way.
    ids <- b$ids %||% character()
    labels <- b$labels %||% character()
    use_ids <- length(ids) > 0
    tokens <- if (use_ids) ids else labels
    unit_tok <- rep(list(character()), length(chs))
    if (length(tokens)) {
      # Media rides on the block's LAST toot unless attach = "first".
      walk <- if (identical(b$attach, "first")) {
        seq_along(chs)
      } else rev(seq_along(chs))
      k <- 1
      for (tok in tokens) {
        if (length(unit_tok[[walk[k]]]) >= 4 && k < length(walk)) k <- k + 1
        unit_tok[[walk[k]]] <- c(unit_tok[[walk[k]]], tok)
      }
    }
    for (ci in seq_along(chs)) {
      units[[length(units) + 1]] <- list(
        text = chs[ci],
        ids = if (use_ids) unit_tok[[ci]] else character(),
        labels = if (!use_ids) unit_tok[[ci]] else character()
      )
    }
  }
  units <- Filter(function(u) nzchar(trimws(u$text)) || length(u$ids), units)
  if (!length(units)) stop("Nothing to post: the text is empty after conversion.")
  if (number && length(units) > 1) {
    n <- length(units)
    units <- lapply(seq_len(n), function(i) {
      list(text = paste0(units[[i]]$text, "\n\n(", i, "/", n, ")"),
           ids = units[[i]]$ids,
           labels = units[[i]]$labels)
    })
  }
  units
}

# Low-level poster: text -> one status, or a self-reply thread when the
# text needs several. `images` are uploaded to /api/v2/media first (alt
# text from `alts`) and attached to the first status. Alternatively pass
# `blocks`, a list of list(text=, images=, alts=, attach=) — each block
# posts as its own toot(s) with its media riding on its first/last toot,
# which keeps an embedded image in the same toot as its paragraph.
# Returns the root status (its $url is the thread's public permalink).
mastodon_post <- function(text,
                          images = character(),
                          alts = character(),
                          visibility = c("public", "unlisted", "private"),
                          language = "en",
                          number = TRUE,
                          sleep = 1,
                          blocks = NULL,
                          limit = 300) {
  visibility <- match.arg(visibility)
  token <- mastodon_write_token()
  if (is.null(blocks)) {
    blocks <- list(list(text = text, images = images, alts = alts,
                        attach = "first"))
  }
  for (bi in seq_along(blocks)) {
    blocks[[bi]]$ids <- mastodon_upload(
      sub("^/", "", blocks[[bi]]$images %||% character()),
      blocks[[bi]]$alts %||% character(), token
    )
  }
  units <- toot_plan(blocks, number = number, limit = limit)

  root <- NULL
  prev <- NULL
  for (i in seq_along(units)) {
    form <- list(status = units[[i]]$text, visibility = visibility, language = language)
    if (!is.null(prev)) form$in_reply_to_id <- prev$id
    if (length(units[[i]]$ids)) {
      grp <- units[[i]]$ids
      form <- c(form, stats::setNames(as.list(grp),
                                      rep("media_ids[]", length(grp))))
    }
    prev <- mastodon_call("/api/v1/statuses", "POST", token, form = form)
    if (is.null(root)) root <- prev
    message("Posted ", i, "/", length(units), ": ", prev$url)
    Sys.sleep(sleep)
  }
  invisible(list(url = root$url, id = root$id, statuses = length(units)))
}

# Pull a `field: |` block scalar out of front-matter lines (used for
# direct-to-feed descriptions).
fm_block <- function(fm, field) {
  i <- grep(paste0("^", field, ":\\s*\\|"), fm)[1]
  if (is.na(i)) return(NULL)
  j <- i + 1
  out <- character()
  while (j <= length(fm) && (grepl("^\\s", fm[j]) || !nzchar(trimws(fm[j])))) {
    out <- c(out, sub("^  ", "", fm[j]))
    j <- j + 1
  }
  paste(out, collapse = "\n")
}

# Insert or replace a single-line front-matter field within `lines`
# (front matter only, i.e. before its closing ---).
fm_set <- function(lines, field, value) {
  stops <- which(lines == "---")
  end <- stops[2]
  pat <- paste0("^", field, ":")
  hit <- grep(pat, lines[2:(end - 1)])
  new_line <- paste0(field, ": \"", value, "\"")
  if (length(hit)) {
    lines[2 + hit[1] - 1] <- new_line
  } else {
    lines <- c(lines[seq_len(end - 1)], new_line, lines[end:length(lines)])
  }
  lines
}

# Alt text for one image, from its markdown hit ("" for front-matter
# images): alt-file="..." > fig-alt="..." > ![bracket alt] > sidecar
# <image-stem>-alt.txt (same convention the alt-file.lua filter applies
# when rendering the page). Paths are project-root relative; a leading /
# is ignored.
alt_for_image <- function(path, hit = "") {
  grab <- function(pat) {
    v <- sub(pat, "\\1", hit, perl = TRUE)
    if (!identical(v, hit) && nzchar(v)) v else ""
  }
  af <- grab('^.*?alt-file="([^"]*)".*$')
  if (nzchar(af)) {
    p <- sub("^/", "", af)
    if (file.exists(p)) {
      return(trimws(paste(readLines(p, warn = FALSE), collapse = "\n")))
    }
    message("alt-file not found for ", path, ": ", af)
  }
  fa <- grab('^.*?fig-alt="([^"]*)".*$')
  if (nzchar(fa)) return(fa)
  ba <- grab('^!\\[([^\\]]*)\\].*$')
  if (nzchar(ba)) return(ba)
  stem <- sub("\\.[a-zA-Z0-9]+$", "", sub("^/", "", path))
  sidecar <- paste0(stem, "-alt.txt")
  if (file.exists(sidecar)) {
    return(trimws(paste(readLines(sidecar, warn = FALSE), collapse = "\n")))
  }
  ""
}

# Split markdown into blocks at embedded images: each block gathers
# consecutive text paragraphs plus any images that trail them (an image
# belongs to the paragraph above it). Returns list(text=, images=,
# alts=) with alt text resolved per image; front-matter images should be
# prepended to the first block's images/alts by the caller.
toot_blocks <- function(md, lead_own = TRUE) {
  paras <- trimws(unlist(strsplit(md, "\n[ \t]*\n+")))
  paras <- paras[nzchar(paras)]
  blocks <- list()
  text <- character()
  imgs <- list()  # list(path=, hit=)
  flushed_lead <- !lead_own
  flush <- function() {
    if (!length(text) && !length(imgs)) return(invisible())
    paths <- vapply(imgs, function(x) x$path, "")
    hits <- vapply(imgs, function(x) x$hit, "")
    blocks[[length(blocks) + 1]] <<- list(
      text = paste(text, collapse = "\n\n"),
      images = paths,
      alts = if (length(paths)) {
        unlist(mapply(alt_for_image, paths, hits, USE.NAMES = FALSE))
      } else character()
    )
    text <<- character()
    imgs <<- list()
    # Any flush completes lead handling — without this, an
    # image-triggered flush is followed by a bogus one-paragraph flush.
    flushed_lead <<- TRUE
  }
  for (p in paras) {
    if (grepl("^!\\[[^\\]]*\\]\\([^)\\s]+\\)", p, perl = TRUE)) {
      imgs[[length(imgs) + 1]] <- list(
        path = sub("^!\\[[^\\]]*\\]\\(([^)\\s]+)\\).*$", "\\1", p, perl = TRUE),
        hit = p
      )
    } else {
      # The lead paragraph always stands alone as its own toot.
      if (length(imgs)) flush()
      if (!flushed_lead && length(text)) flush()
      text <- c(text, p)
    }
  }
  flush()
  blocks
}

# Escape a literal string for a perl regex.
re_escape <- function(x) gsub("[][\\\\{}()*+?.$^|]", "\\\\\\0", x, perl = TRUE)

# Hashtag tag words inline where they appear in toot text — "the GEO
# Group (24,040)" -> "the #GEOGroup (24,040)" — case-insensitive, at
# word boundaries, never inside URLs. Returns the text and, per tag,
# whether it was found (so unfound tags can be appended elsewhere).
tag_inline_hashtags <- function(text, tags) {
  used <- logical(length(tags))
  for (ti in order(nchar(tags), decreasing = TRUE)) {
    tag <- tags[ti]
    # URL spans (recomputed per tag: earlier replacements shift offsets)
    urls <- gregexpr("https?://[^\\s)]+", text, perl = TRUE)[[1]]
    u_start <- urls[urls > 0]
    u_end <- u_start + attr(urls, "match.length")[urls > 0] - 1
    words <- strsplit(tag, "\\s+")[[1]]
    pat <- paste0("(?<![#[:alnum:]_])",
                  paste(re_escape(words), collapse = "\\s+"),
                  "(?![[:alnum:]_])")
    m <- gregexpr(pat, text, perl = TRUE, ignore.case = TRUE)[[1]]
    if (m[1] < 0) next
    lens <- attr(m, "match.length")
    in_url <- if (length(u_start)) {
      m <= u_end & (m + lens - 1) >= u_start
    } else rep(FALSE, length(m))
    starts <- m[!in_url]
    lens <- lens[!in_url]
    if (!length(starts)) next
    repl <- paste0("#", gsub("\\s+", "", tag))
    for (j in rev(seq_along(starts))) {
      text <- paste0(substr(text, 1, starts[j] - 1), repl,
                     substr(text, starts[j] + lens[j], nchar(text)))
    }
    used[ti] <- TRUE
  }
  list(text = text, used = used)
}

# Post one micro item to Mastodon. `file` may be a path, a slug, or a
# partial file name under micro/. With `dry_run = TRUE`, returns the
# toot text and media without posting. The status URL is written back as
# `mastodon:` and, when the item has no Discuss link yet, as `discuss:`.
micro_toot <- function(file, echo = TRUE, hashtags = TRUE, dry_run = FALSE, ...) {
  dots <- list(...)
  path <- file
  if (!file.exists(path)) {
    exact <- file.path("micro", paste0(sub("[.]qmd$", "", file), ".qmd"))
    if (file.exists(exact)) {
      path <- exact
    } else {
      cand <- list.files("micro", pattern = file, full.names = TRUE)
      if (length(cand) != 1L) {
        stop("No single micro item matches: ", file)
      }
      path <- cand
    }
  }
  lines <- readLines(path, warn = FALSE)
  end <- which(lines == "---")[2]
  fm <- lines[2:(end - 1)]
  body <- trimws(paste(lines[(end + 1):length(lines)], collapse = "\n"))

  # Per-item toot length override (`toot-limit:` front matter). Raising
  # it can bind paragraphs into a single toot; Mastodon's hard cap is
  # 500, and the Bluesky echo truncates at 300.
  if (is.null(dots$limit)) {
    tl <- fm_value(fm, "toot-limit")
    if (!is.null(tl)) dots$limit <- as.integer(tl)
  }

  # Toot text: the `description:` block when present, else the body —
  # unless `toot-source: body` opts out (use it when `description:` is
  # only a shortened feed excerpt; the toot then posts the full body).
  text <- if (identical(fm_value(fm, "toot-source"), "body")) {
    body
  } else {
    fm_block(fm, "description") %||% body
  }
  if (!nzchar(trimws(text))) stop("No text to post in ", path)

  # Toot blocks: text runs between embedded images, each image attached
  # to the paragraph group it trails (so a map lands in the same toot as
  # its text). Front-matter image:/image2: lead the first block instead.
  # Fenced-div markers (:::) and the {{blogcard}} card marker are page
  # structure, not toot content.
  src_text <- text
  toot_src <- trimws(gsub("(?m)^\\s*\\{\\{blogcard\\}\\}\\s*$", "",
                          gsub("(?m)^\\s*:::.*$", "", src_text, perl = TRUE),
                          perl = TRUE))
  blocks <- toot_blocks(toot_src)
  blocks <- lapply(blocks, function(b) {
    b$text <- md_to_toot(b$text)
    b
  })
  fm_imgs <- c(fm_value(fm, "image"), fm_value(fm, "image2"))
  fm_imgs <- fm_imgs[!is.na(fm_imgs) & nzchar(fm_imgs)]
  fm_alts <- c(fm_value(fm, "image-alt"), fm_value(fm, "image2-alt"))
  fm_alts <- fm_alts[!is.na(fm_alts)]
  if (length(fm_imgs)) {
    blocks[[1]]$images <- c(fm_imgs, blocks[[1]]$images %||% character())
    blocks[[1]]$alts <- c(fm_alts, blocks[[1]]$alts %||% character())
    blocks[[1]]$attach <- "first"
  }

  # Tags: hashtag tag words inline wherever they appear in the toot
  # text; tags that never appear are appended to the END OF THE FIRST
  # toot (user's choice, 2026-12-27) via the block's $tail, which is
  # added after chunking so it can push that toot past the 300-char
  # soft limit (still far under Mastodon's 500).
  if (hashtags) {
    cats <- fm_categories(fm)
    used <- logical(length(cats))
    for (bi in seq_along(blocks)) {
      if (!length(cats)) break
      res <- tag_inline_hashtags(blocks[[bi]]$text, cats)
      blocks[[bi]]$text <- res$text
      used <- used | res$used
    }
    remaining <- cats[!used]
    if (length(remaining)) {
      blocks[[1]]$tail <- paste0(
        "\n\n",
        paste0("#", gsub("[^\\p{L}\\p{N}-]+", "",
                         gsub("\\s+", "", remaining), perl = TRUE),
               collapse = " ")
      )
    }
  }
  last <- length(blocks)
  if (!echo && !grepl("«", paste(sapply(blocks, `[[`, "text"), collapse = " "),
                      fixed = TRUE)) {
    blocks[[last]]$text <- paste0(blocks[[last]]$text, " «")
  }

  if (dry_run) {
    blocks <- lapply(blocks, function(b) {
      b$labels <- basename(b$images %||% character())
      b
    })
    units <- toot_plan(blocks, number = TRUE, limit = dots$limit %||% 300)
    return(list(path = path, blocks = blocks, units = units))
  }

  res <- do.call(mastodon_post, c(list(blocks = blocks), dots))
  lines <- fm_set(lines, "mastodon", res$url)
  if (!length(grep("^discuss:", lines[2:(which(lines == "---")[2] - 1)]))) {
    lines <- fm_set(lines, "discuss", res$url)
  }
  writeLines(lines, path)
  sync_feed()
  message("Posted ", path, " -> ", res$url)
  invisible(res)
}

# Post every micro item still queued (`mastodon: queue` in its front
# matter). Queue an item with micro_new(..., mastodon = TRUE) or add the
# line by hand.
mastodon_flush <- function(echo = TRUE, dry_run = FALSE) {
  paths <- list.files("micro", pattern = "[.]qmd$", full.names = TRUE)
  queued <- character()
  for (p in paths) {
    lines <- readLines(p, warn = FALSE)
    end <- which(lines == "---")[2]
    if (is.na(end)) next
    if (identical(fm_value(lines[2:(end - 1)], "mastodon"), "queue")) {
      queued <- c(queued, p)
    }
  }
  if (!length(queued)) {
    message("No queued items.")
    return(invisible(character()))
  }
  message(if (dry_run) "Previewing " else "Posting ",
          length(queued), " queued item(s).")
  previews <- list()
  for (p in queued) {
    res <- micro_toot(p, echo = echo, dry_run = dry_run)
    if (dry_run) {
      cat("=== ", p, " ===\n", sep = "")
      for (b in res$blocks) {
        if (length(b$images)) {
          cat("[media: ", paste(basename(b$images), collapse = ", "),
              "]\n", sep = "")
        }
      }
      for (i in seq_along(res$units)) {
        u <- res$units[[i]]
        med <- if (length(u$labels)) paste(u$labels, collapse = ", ") else ""
        cat("---- toot ", i, "/", length(res$units), " (media: ",
            if (nzchar(med)) med else "none", ") ----\n", sep = "")
        cat(u$text, "\n")
      }
      cat("\n")
      previews[[length(previews) + 1]] <- res
    }
  }
  invisible(if (dry_run) previews else queued)
}

# ---- Feed pull -> editable micro note ----------------------------------------

# Convert a feed-pull stub (feed-pulls/*.yml) into an editable micro note
# (micro/*.qmd). The stub's dek becomes the note's feed description and
# its opening paragraph; the post the stub pointed at becomes a horizontal
# blog-link card (blog-* front matter) rendered at the end of the item —
# on the feed listing and, via micro-chrome.lua, after the standalone
# page's body. Local pulls (path pointing at a posts/*.qmd) inherit
# title, description, and image from that post's front matter. The stub
# is removed so the item isn't listed twice; if the stub came from the
# woborders RSS, its URL is appended to data/feed_skips.yml so the
# fetcher doesn't recreate the stub.
#
#   source("micro_new.R")
#   pull_to_micro("2026-12-04-sample-pull-local")   # by name, no .yml
#   pull_to_micro("rss-2026-12-01-...yml", slug = "x", tags = c("ai"))
pull_to_micro <- function(stub,
                          slug = NULL,
                          tags = NULL,
                          title = NULL,
                          thread = NULL,
                          discuss = TRUE,
                          skip = TRUE) {
  if (!requireNamespace("yaml", quietly = TRUE)) {
    stop("pull_to_micro() needs the yaml package")
  }
  cand <- stub
  if (!file.exists(cand)) {
    cand <- file.path("feed-pulls", paste0(sub("[.]yml$", "", stub), ".yml"))
  }
  if (!file.exists(cand)) {
    cand <- list.files("feed-pulls", pattern = stub, full.names = TRUE)
  }
  if (length(cand) != 1L || !file.exists(cand)) {
    stop("No single feed-pulls stub matches: ", stub)
  }
  y <- yaml::read_yaml(cand)

  # Local pulls point at a post's .qmd (relative to the stub's own
  # directory); inherit title, description, and image from its front
  # matter when the stub doesn't override them.
  post_fm <- NULL
  local_path <- if (!is.null(y$path) && grepl("[.]qmd$", y$path)) {
    norm <- file.path(dirname(cand), y$path)
    if (file.exists(norm)) norm else if (file.exists(y$path)) y$path
  }
  if (!is.null(local_path)) {
    lines <- readLines(local_path, warn = FALSE)
    end <- which(lines == "---")[2]
    post_fm <- lines[2:(end - 1)]
  }
  fmget <- function(key) {
    if (!is.null(y[[key]]) && nzchar(y[[key]])) return(y[[key]])
    if (!is.null(post_fm)) return(fm_value(post_fm, key))
    NULL
  }

  t_title <- title %||% fmget("title")
  dek <- fmget("description") %||% ""
  img <- fmget("image")
  date_chr <- y$date
  cats <- if (!is.null(tags)) {
    tags
  } else if (!is.null(y$categories)) {
    unlist(y$categories)
  } else if (!is.null(post_fm)) {
    fm_categories(post_fm)
  } else {
    character()
  }

  if (is.null(slug)) slug <- slugify(substr(gsub("\\s+", " ", t_title), 1, 40))
  slug <- slugify(slug)
  # Keep the post's own title rather than title-casing the slug.
  title_val <- t_title %||% tools::toTitleCase(gsub("-", " ", slug))

  # The blog-link card target: local .qmd paths become root-relative
  # .html URLs; external URLs pass through.
  blog_url <- if (grepl("^https?://", y$path)) {
    y$path
  } else {
    paste0("/", sub("[.]qmd$", ".html", sub("^([.][.]/)+", "", y$path)))
  }
  discuss_url <- if (isTRUE(discuss) && grepl("^https?://", blog_url)) blog_url

  # External pulls came from the RSS fetcher: record the URL in
  # feed_skips.yml so fetch-woborders.R doesn't recreate the stub.
  if (isTRUE(skip) && !is.null(y[["rss-guid"]]) &&
      !is.null(discuss_url)) {
    skips_path <- file.path("data", "feed_skips.yml")
    sk <- readLines(skips_path, warn = FALSE)
    entry <- paste0("  - ", discuss_url)
    if (!any(grepl(discuss_url, sk, fixed = TRUE))) {
      writeLines(c(sk, paste0("  # converted to micro/", date_chr, "-", slug, ".qmd"),
                   entry), skips_path)
      message("Added to feed_skips.yml: ", discuss_url)
    }
  }

  front <- c(
    "---",
    paste0('date: "', date_chr, '"'),
    paste0('title: "', gsub('"', "'", title_val), '"'),
    "type: note",
    if (length(cats)) {
      paste0("categories: [", paste(cats, collapse = ", "), "]")
    },
    if (!is.null(thread)) paste0("thread: ", thread),
    # The dek is the feed text; flesh out the body below it.
    c("description: |", paste0("  ", unlist(strsplit(dek, "\n")))),
    paste0("blog-url: ", blog_url),
    paste0('blog-title: "', gsub('"', "'", t_title), '"'),
    if (!is.null(img)) paste0("blog-image: ", img),
    if (!is.null(y$kicker)) paste0("blog-kicker: ", y$kicker),
    if (!is.null(discuss_url)) paste0('discuss: "', discuss_url, '"'),
    "---",
    "",
    dek
  )
  path <- file.path("micro", paste0(date_chr, "-", slug, ".qmd"))
  writeLines(front, path)
  file.remove(cand)
  message("Converted ", basename(cand), " to ", path, " (stub removed)")
  sync_feed()
  if (interactive()) file.edit(path)
  invisible(path)
}

# Create a feed-pulls stub that pulls a LOCAL page (e.g. talks/*.qmd or
# posts/*.qmd) onto the Feed. Quarto spreads only the stub's own YAML into
# listing items, so the stub carries the title/description/image the post
# card needs: title and image fall back to the target page's front matter,
# with a relative image resolved against the page's own directory. The
# card links through `url:` (the rendered page); `path:` points at the
# source .qmd (relative to feed-pulls/) for the anchor id and for
# pull_to_micro() inheritance.
local_pull <- function(file,
                       date,
                       slug = NULL,
                       tags = character(),
                       kicker = "Talk",
                       description = NULL,
                       title = NULL,
                       image = NULL) {
  if (!file.exists(file)) stop("No such file: ", file)
  fm_lines <- local({
    lines <- readLines(file, warn = FALSE)
    end <- which(lines == "---")[2]
    if (is.na(end) || end < 2) character() else lines[2:(end - 1)]
  })
  date_chr <- format(as.Date(date), "%Y-%m-%d")
  if (is.null(slug)) slug <- slugify(tools::file_path_sans_ext(basename(file)))
  slug <- slugify(slug)
  title_val <- title %||% fm_value(fm_lines, "title") %||%
    tools::toTitleCase(gsub("-", " ", slug))
  img <- image %||% fm_value(fm_lines, "image")
  if (!is.null(img) && !grepl("^https?://|^/", img)) {
    img <- file.path(dirname(file), img)
    img <- if (file.exists(img)) paste0("/", img) else NULL
  }
  dek <- description %||% fm_value(fm_lines, "description")
  url <- paste0("/", sub("[.]qmd$", ".html", file))
  lines <- c(
    "# A pull of a page on carwil.net (created by local_pull()).",
    paste0('title: "', gsub('"', "'", title_val), '"'),
    paste0('date: "', date_chr, '"'),
    "type: post",
    paste0("kicker: ", kicker),
    if (!is.null(dek)) paste0('description: "', gsub('"', "'", dek), '"'),
    if (!is.null(img)) paste0("image: ", img),
    paste0("path: ../", file),
    paste0("url: ", url),
    if (length(tags)) paste0("categories: [", paste(tags, collapse = ", "), "]")
  )
  path <- file.path("feed-pulls", paste0(date_chr, "-", slug, ".yml"))
  writeLines(lines[!vapply(lines, is.null, logical(1))], path)
  sync_feed()
  message("Created ", path)
  invisible(path)
}

# ---- Thread, tag, and month archive pages ----------------------------------
#
# Thread pages (threads/<slug>.qmd), tag pages (tags/<slug>.qmd), and
# month archive pages (months/<yyyy>-mm.qmd) are listing pages using the
# same feed template. sync_feed() creates any that are missing and
# rebuilds the archive index.

# Re-read a simple flat YAML value from front matter lines (works for both
# micro/*.qmd front matter and feed-pulls/*.yml files). Strips inline
# comments and surrounding quotes.
fm_value <- function(fm_lines, field) {
  pat <- paste0("^", field, ":")
  hit <- grep(pat, fm_lines, value = TRUE)[1]
  if (is.na(hit)) return(NULL)
  val <- trimws(sub(pat, "", hit))
  val <- sub("\\s*#.*$", "", val)
  val <- gsub('^"|"$', "", val)
  if (nzchar(val)) val else NULL
}

fm_categories <- function(fm_lines) {
  hit <- grep("^categories:", fm_lines, value = TRUE)[1]
  if (is.na(hit)) return(character())
  val <- gsub("\\[|\\]", "", trimws(sub("^categories:", "", hit)))
  tags <- trimws(strsplit(val, ",")[[1]])
  tags[nzchar(tags)]
}

item_front_matter <- function(path) {
  lines <- readLines(path, warn = FALSE)
  if (grepl("[.]qmd$", path)) {
    end <- which(lines == "---")[2]
    if (is.na(end) || end < 2) return(NULL)
    lines <- lines[2:(end - 1)]
  }
  list(
    thread = fm_value(lines, "thread"),
    categories = fm_categories(lines),
    date = fm_value(lines, "date")
  )
}

thread_page <- function(name) {
  slug <- slugify(name)
  path <- file.path("threads", paste0(slug, ".qmd"))
  dir.create("threads", showWarnings = FALSE)
  if (file.exists(path)) {
    message("Thread page already exists: ", path)
    return(invisible(path))
  }
  writeLines(c(
    "---",
    paste0('title: "Thread: ', name, '"'),
    paste0('thread-name: "', name, '"'),
    "listing:",
    "  - id: thread-listing",
    '    contents: ["../micro/**/*.qmd", "../feed-pulls/*.yml"]',
    "    include:",
    paste0('      thread: "', name, '"'),
    "    type: custom",
    "    template: ../_includes/feed-listing.ejs.md",
    '    sort: "date asc"',
    "    feed: true",
    "    template-params:",
    "      show-tabs: false",
    "      thread-page: true",
    '      thread-base: "/threads/"',
    '      tag-base: "/tags/"',
    "format:",
    "  html:",
    "    css: ../_includes/feed.css",
    "---",
    "",
    paste0("Items in the thread **", name, "**, oldest first.")
  ), path)
  message("Created ", path)
  invisible(path)
}

# Intro text shown at the top of a tag archive page, from
# data/tag_intros.yml (keyed by tag slug; markdown). NULL if absent.
tag_intro <- function(slug) {
  path <- file.path("data", "tag_intros.yml")
  if (!file.exists(path)) return(NULL)
  intros <- yaml::read_yaml(path)
  intro <- intros[[slug]]
  if (is.null(intro)) return(NULL)
  paste(intro, collapse = "\n")
}

tag_page <- function(tag) {
  slug <- slugify(tag)
  path <- file.path("tags", paste0(slug, ".qmd"))
  dir.create("tags", showWarnings = FALSE)
  intro <- tag_intro(slug)
  body <- if (is.null(intro)) {
    paste0("Feed items tagged **", tag, "**, newest first.")
  } else {
    intro
  }
  if (file.exists(path)) {
    # Refresh the intro when one is defined for this tag; front matter
    # is left untouched.
    lines <- readLines(path, warn = FALSE)
    stops <- which(lines == "---")
    if (!is.null(intro) && length(stops) >= 2) {
      out <- c(lines[seq_len(stops[2])], "", body)
      if (!identical(out, lines)) {
        writeLines(out, path)
        message("Updated intro: ", path)
      }
    }
    message("Tag page already exists: ", path)
    return(invisible(path))
  }
  writeLines(c(
    "---",
    paste0('title: "Tag: ', tag, '"'),
    paste0('tag-name: "', tag, '"'),
    "listing:",
    "  - id: tag-listing",
    '    contents: ["../micro/**/*.qmd", "../feed-pulls/*.yml"]',
    "    include:",
    paste0("      categories: ", tag),
    "    type: custom",
    "    template: ../_includes/feed-listing.ejs.md",
    '    sort: "date desc"',
    "    feed: true",
    "    template-params:",
    "      show-tabs: false",
    '      thread-base: "/threads/"',
    '      tag-base: "/tags/"',
    "format:",
    "  html:",
    "    css: ../_includes/feed.css",
    "---",
    "",
    body
  ), path)
  message("Created ", path)
  invisible(path)
}

# Month archive page for one calendar month ("2026-12"); the feed
# template filters the listing to that month via template-params.
month_page <- function(ym) {
  yr <- substr(ym, 1, 4)
  label <- paste(month.name[as.integer(substr(ym, 6, 7))], yr)
  path <- file.path("months", paste0(ym, ".qmd"))
  dir.create("months", showWarnings = FALSE)
  if (file.exists(path)) {
    return(invisible(path))
  }
  writeLines(c(
    "---",
    paste0('title: "Feed \u2014 ', label, '"'),
    "listing:",
    "  - id: month-listing",
    '    contents: ["../micro/**/*.qmd", "../feed-pulls/*.yml"]',
    "    type: custom",
    "    template: ../_includes/feed-listing.ejs.md",
    '    sort: "date desc"',
    "    template-params:",
    "      show-tabs: false",
    paste0('      month-filter: "', ym, '"'),
    '      thread-base: "/threads/"',
    '      tag-base: "/tags/"',
    "format:",
    "  html:",
    "    css: ../_includes/feed.css",
    "---",
    "",
    paste0(
      "Feed items from **", label, "**, newest first. ",
      "The latest items are on the [Feed page](/feed.html)."
    )
  ), path)
  message("Created ", path)
  invisible(path)
}

# Rebuild months/index.qmd, the archive index: one link per month that
# has feed items, newest first. Rewritten only when the content changes.
months_index <- function(months) {
  dir.create("months", showWarnings = FALSE)
  path <- file.path("months", "index.qmd")
  entries <- vapply(sort(months, decreasing = TRUE), function(ym) {
    yr <- substr(ym, 1, 4)
    mo <- month.name[as.integer(substr(ym, 6, 7))]
    paste0("- [", mo, " ", yr, "](/months/", ym, ".html)")
  }, character(1))
  content <- c(
    "---",
    'title: "Feed archive"',
    'description: "Monthly archives of the Feed"',
    "---",
    "",
    "Monthly archives of the Feed, newest first. The latest items are",
    "always on the [Feed page](/feed.html).",
    "",
    entries
  )
  if (file.exists(path)) {
    old <- readLines(path, warn = FALSE)
    if (identical(old, content)) return(invisible(path))
  }
  writeLines(content, path)
  message("Wrote ", path)
  invisible(path)
}

# Scan micro/ and feed-pulls/ front matter and create any thread, tag, or
# month archive pages that don't exist yet, then rebuild the archive index.
# Canonical tag display names live in the tag pages' `tag-name:` front
# matter. Quarto's listing `include: categories:` matches exact strings,
# so a case/hyphen variant ("Bolivia" vs "bolivia", "artificial
# intelligence" vs "artificial-intelligence") would silently drop an
# item from its tag page. normalize_categories() rewrites variant
# spellings in place; sync_feed() runs it over every item before
# collecting tags.
canonical_tags <- function() {
  map <- character()
  for (p in list.files("tags", pattern = "[.]qmd$", full.names = TRUE)) {
    nm <- fm_value(readLines(p, warn = FALSE), "tag-name")
    if (!is.null(nm)) map[slugify(nm)] <- nm
  }
  map
}

normalize_categories <- function(path, map) {
  lines <- readLines(path, warn = FALSE)
  i <- grep("^categories:", lines)[1]
  if (is.na(i)) return(invisible())
  tags <- fm_categories(lines[i])
  if (!length(tags)) return(invisible())
  canon <- map[slugify(tags)]
  fixed <- ifelse(is.na(canon), tags, canon)
  fixed <- fixed[!duplicated(slugify(fixed))]
  new_line <- paste0("categories: [", paste(fixed, collapse = ", "), "]")
  if (!identical(new_line, trimws(lines[i]))) {
    lines[i] <- new_line
    writeLines(lines, path)
    message("Normalized tags in ", path, " -> ", new_line)
  }
}

sync_feed <- function() {
  paths <- c(
    list.files("micro", pattern = "[.]qmd$", full.names = TRUE),
    list.files("feed-pulls", pattern = "[.]yml$", full.names = TRUE)
  )
  tagmap <- canonical_tags()
  for (p in paths) normalize_categories(p, tagmap)
  threads <- character()
  tags <- character()
  months <- character()
  for (p in paths) {
    fm <- item_front_matter(p)
    if (is.null(fm)) next
    if (!is.null(fm$thread)) threads <- union(threads, fm$thread)
    tags <- union(tags, fm$categories)
    if (!is.null(fm$date) && grepl("^[0-9]{4}-[0-9]{2}", fm$date)) {
      months <- union(months, substr(fm$date, 1, 7))
    }
  }
  for (t in threads) thread_page(t)
  for (t in tags) tag_page(t)
  for (m in months) month_page(m)
  if (length(months)) months_index(months)
  invisible(list(threads = threads, tags = tags, months = months))
}

# Open the feed-authoring guide (_drafts/feed-authoring-guide.html) in the
# RStudio Viewer pane (falls back to the browser elsewhere). Re-renders it
# from the .qmd first if the qmd is newer than the HTML.
feed_guide <- function(render = TRUE) {
  # Feed tooling assumes the project root is the working directory
  if (!file.exists("_drafts/feed-authoring-guide.qmd")) {
    stop("feed-authoring-guide.qmd not found under the working directory; ",
         "setwd() to the project root (or source micro_new.R from there)")
  }
  # Work with absolute paths: the render step cd's into _drafts, so
  # root-relative paths would stop resolving.
  src <- normalizePath("_drafts/feed-authoring-guide.qmd")
  html <- sub("[.]qmd$", ".html", src)
  if (render && (!file.exists(html) || file.mtime(src) > file.mtime(html)) &&
      nzchar(Sys.which("quarto"))) {
    owd <- setwd(dirname(src))
    on.exit(setwd(owd), add = TRUE)
    invisible(system(paste("quarto render", shQuote(basename(src)), "--to html")))
  }
  if (!file.exists(html)) stop("Guide not found (and not rendered): ", html)
  # options("viewer") is set whenever R runs inside RStudio — more
  # reliable than rstudioapi, which is only usable once its hooks load.
  viewer <- getOption("viewer")
  if (is.function(viewer)) {
    viewer(html)
  } else if (requireNamespace("rstudioapi", quietly = TRUE) &&
             rstudioapi::isAvailable()) {
    rstudioapi::viewer(html)
  } else {
    utils::browseURL(html)
  }
  invisible(html)
}

# Terminal entry point (runs only when executed directly, not when this
# file is sourced by fetch-woborders.R)
if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) == 0) {
    stop("Usage: Rscript micro_new.R <note|quote|post> [slug] [tag1,tag2,...]\n",
         "       Rscript micro_new.R toot <slug-or-file>   # post to Mastodon")
  }
  if (args[1] == "toot") {
    micro_toot(args[2])
  } else {
    micro_new(
      type = args[1],
      slug = if (length(args) >= 2) args[2],
      tags = if (length(args) >= 3) strsplit(args[3], ",")[[1]] else character()
    )
  }
}
