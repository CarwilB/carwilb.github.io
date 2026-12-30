<%
// Feed listing template for carwil.net
// Item types (front matter `type`):
//   note  — short comment; body is the post (first paragraph shows on the feed)
//   quote — reading quotation; front matter: quote, source-title, source-author,
//           source-outlet, date-read (all markdown-enabled), optional context-url
//   post  — pull of a longer post (feed-pulls/*.yml: title, description, image,
//           path, kicker, subscribe)
// Optional `thread: <name>` on any item groups it into a thread; the feed
// shows "Part N of M" linking to the thread's earliest entry.
const MONTHS = ["January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December"];
// item.date is an ISO string on pages that set date-format: "iso", and a
// formatted string ("Dec 10, 2026") elsewhere; normalize both to a match
// array of (unused, year, month, day).
const monthIndex = (name) =>
  MONTHS.findIndex((m) => m.toLowerCase().startsWith(name.toLowerCase().slice(0, 3)));
const dateParts = (d) => {
  const s = String(d || "");
  const iso = /^(\d{4})-(\d{2})-(\d{2})/.exec(s);
  if (iso) return iso;
  const f = /^([A-Za-z]+)\s+(\d{1,2}),?\s+(\d{4})/.exec(s);
  if (f) {
    const mo = monthIndex(f[1]) + 1;
    if (mo) {
      return [s, f[3], String(mo).padStart(2, "0"),
        String(parseInt(f[2], 10)).padStart(2, "0")];
    }
  }
  return null;
};
const tagList = (item) =>
  Array.isArray(item.categories) ? item.categories :
  (item.categories ? [item.categories] : []);
const slugTag = (t) =>
  String(t).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
const monthBase = templateParams["month-base"] || "/months/";
const threadBase = templateParams["thread-base"] || "/threads/";
const monthFilter = templateParams["month-filter"] || null;
const discussList = (item) =>
  Array.isArray(item.discuss) ? item.discuss : (item.discuss ? [item.discuss] : []);
const hostLabel = (u) => {
  try {
    const h = new URL(u).hostname;
    if (h.includes("mastodon")) return "Mastodon";
    if (h.includes("bsky")) return "Bluesky";
    return h.replace(/^www\./, "");
  } catch (e) { return "Discuss"; }
};
// Anchor id for an item, derived from its local path; used by the
// permalink fragment (#feed-<slug>) in date links and RSS links.
// Posts laid out as <dir>/index.qmd fall back to the directory name so
// that two such pulls don't collide on "feed-index".
const itemAnchor = (item) => {
  const parts = String(item.path || "").split("/").filter((p) => p && p !== "." && p !== "..");
  let base = (parts.pop() || "").replace(/\.(qmd|yml|md|html)$/, "");
  if (!base || base === "index") base = parts.pop() || base;
  return "feed-" + (base || slugTag(item.title || "item"));
};
// Thread membership: items arrive sorted date-descending.
const threadItems = {};
for (const it of items) {
  if (it.thread) (threadItems[it.thread] = threadItems[it.thread] || []).push(it);
}
%>

```{=html}
<% if (templateParams["show-tabs"] !== false) { %>
<div class="feed-tabs">
<a href="#" class="feed-tab active" data-feed-tab="">All</a>
<a href="#" class="feed-tab" data-feed-tab="note">Notes</a>
<a href="#" class="feed-tab" data-feed-tab="quote">Quotes</a>
<a href="#" class="feed-tab" data-feed-tab="post">Posts</a>
<a href="feed.xml" class="feed-tab feed-tab-rss" title="RSS feed for the microblog">RSS</a>
</div>
<% } %>
<div class="feed-items">
<%
let feedLastMonth = "";
for (const item of items) {
  const type = item.type || "note";
  const tags = tagList(item);
  const tagAttr = tags.map(slugTag).join(" ");
  const dateMatch = dateParts(item.date);
  const monthLabel = dateMatch
    ? MONTHS[parseInt(dateMatch[2], 10) - 1] + " " + dateMatch[1]
    : "";
  const dateLabel = dateMatch
    ? parseInt(dateMatch[3], 10) + " " +
      MONTHS[parseInt(dateMatch[2], 10) - 1].slice(0, 3) + " " + dateMatch[1]
    : String(item.date || "");
  // A .qmd path means the listing gave no rendered url — link the
  // rendered page instead of the source file.
  const rawHref = item.url || item.path || "#";
  const href = /\.qmd$/.test(String(rawHref))
    ? String(rawHref).replace(/\.qmd$/, ".html")
    : rawHref;
  // Front-matter `continue-anchor:` sends the "Continue reading" link to
  // a mid-page anchor instead of the top of the item's page.
  const continueHref = href + (item["continue-anchor"] ? "#" + item["continue-anchor"] : "");
  const itemId = itemAnchor(item);
  const ym = dateMatch ? dateMatch[1] + "-" + dateMatch[2] : "";
  if (monthFilter && ym !== monthFilter) continue;
  // "Read in context" (quotes): if context-url carries its own #:~:text=
  // fragment use it verbatim; otherwise build a Scroll-to-Text fragment
  // from the quote's first sentence, so the browser highlights the exact
  // quoted passage. Mismatches degrade gracefully (page just opens).
  const contextUrl = item["context-url"] ? String(item["context-url"]) : "";
  const quotePlain = String(item.quote || "")
    .replace(/[*_`>]/g, "")
    .replace(/^[\s“”"']+|[\s“”"']+$/g, "")
    .replace(/\s+/g, " ")
    .trim();
  const quoteFirst = (quotePlain.split(/(?<=[.!?])\s+/)[0] || quotePlain)
    .replace(/[.!?,;:…"')\]]+$/, "")
    .slice(0, 160);
  const contextHref = !contextUrl
    ? ""
    : (contextUrl.includes(":~:")
      ? contextUrl
      : contextUrl + "#:~:text=" + encodeURIComponent(quoteFirst));
  // Body text is substituted after render, so guess "runs long" from the
  // word count ("92 words"); front matter `continue: true|false` overrides.
  const wordCount = parseInt(String(item["word-count"] || ""), 10);
  const showContinue = item.continue !== undefined
    ? !!item.continue
    : (wordCount > 45);
  // Position of this item within its thread. Thread members are sorted by
  // date here so part numbers are correct regardless of listing order
  // (the main feed is date-desc, thread pages are date-asc).
  const thread = item.thread
    ? (threadItems[item.thread] || []).slice()
        .sort((a, b) => String(a.date).localeCompare(String(b.date)))
    : null;
  const threadPart = thread ? thread.indexOf(item) + 1 : 0;
  const threadStart = thread ? thread[0] : null;
  if (monthLabel && monthLabel !== feedLastMonth) {
%>
<div class="feed-month"><%= monthLabel %></div>
<%
  }
  feedLastMonth = monthLabel;
%>
<% if (type === "post") { %>
<% // wide-image front matter: a borderless, horizontally scrolling
   // panoramic strip (like Wikipedia's Wide image template) replaces
   // the small cover thumbnail. %>
<div class="feed-item feed-item-post<% if (!item.image || item["wide-image"]) { %> feed-item-noimage<% } %>" id="<%= itemId %>" data-feed-type="post" data-tags="<%= tagAttr %>" <%= metadataAttrs(item) %>>
<% if (item.image && !item["wide-image"]) { %>
<div class="feed-post-image"><a href="<%- href %>"><img src="<%- item.image %>"<% if (item["image-alt"]) { %> alt="<%= item["image-alt"] %>"<% } %> loading="lazy"></a></div>
<% } %>
<div class="feed-item-main">
<div class="feed-kicker"><%= item.kicker || "Longer post" %></div>
<h2 class="feed-post-title"><a href="<%- href %>"><%= item.title %></a></h2>
```
<%= item.description || "" %>
```{=html}
<div class="feed-actions"><a href="<%- href %>">Read →</a><% if (item.subscribe) { %> <a href="<%- item.subscribe %>">Subscribe</a><% } %></div>
</div>
<div class="feed-item-meta">
<div class="feed-meta-label">Published</div>
<a href="<%- href %>"><%= dateLabel %></a>
<% if (thread) { %>
<div class="feed-meta-label">Thread</div>
<% if (templateParams["thread-page"]) { %><span class="feed-thread-link">Part <%= threadPart %> of <%= thread.length %></span><% } else if (templateParams["thread-base"]) { %><a class="feed-thread-link" href="<%- templateParams["thread-base"] + slugTag(item.thread) + ".html" %>" title="View the full thread">Part <%= threadPart %> of <%= thread.length %></a><% } else { %><a class="feed-thread-link" href="<%- threadStart.path %>" title="View this thread from the beginning">Part <%= threadPart %> of <%= thread.length %></a><% } %>
<% } %>
<% var disc = discussList(item); if (disc.length) { %>
<div class="feed-meta-label">Discuss</div>
<div class="feed-discuss">
<% for (const d of disc) { %>
<a href="<%- d %>"><%= hostLabel(d) %> ↗</a>
<% } %>
</div>
<% } %>
<% if (tags.length) { %>
<div class="feed-meta-label">Tags</div>
<div class="feed-tags">
<% for (const t of tags) { %>
<a class="feed-tag" href="<%- templateParams["tag-base"] ? templateParams["tag-base"] + slugTag(t) + ".html" : "?tag=" + slugTag(t) %>" data-tag="<%= slugTag(t) %>"><%= t %></a>
<% } %>
</div>
<% } %>
</div>
<% // wide-image front matter: borderless panoramic strip on its own
   // full-width row, after the post summary and meta. %>
<% if (item["wide-image"]) { %>
<div class="wide-image" style="--wide-image-width: <%= item["wide-image-width"] || 1600 %>px">
<a class="lightbox" href="<%- item["wide-image"] %>" data-gallery="<%= itemId %>"<% if (item["wide-image-alt"]) { %> data-glightbox="title: <%= String(item["wide-image-alt"]).replace(/[;:]/g, " ") %>"<% } %>><img src="<%- item["wide-image"] %>"<% if (item["wide-image-alt"]) { %> alt="<%= item["wide-image-alt"] %>"<% } %> loading="lazy"></a>
</div>
<% } %>
</div>
<% } else { %>
<div class="feed-item feed-item-<%= type %>" id="<%= itemId %>" data-feed-type="<%= type %>" data-tags="<%= tagAttr %>" <%= metadataAttrs(item) %>>
<div class="feed-item-body">
<% if (item.image && !item.image2) { %>
<div class="feed-inline-media<% if (item["image-side"] === "right") { %> feed-inline-media-right<% } %>"><a class="lightbox" href="<%- item.image %>" data-gallery="<%= itemId %>"<% if (item["image-alt"]) { %> data-glightbox="title: <%= String(item["image-alt"]).replace(/[;:]/g, " ") %>"<% } %>><img src="<%- item.image %>"<% if (item["image-alt"]) { %> alt="<%= item["image-alt"] %>"<% } %> loading="lazy"></a></div>
<% } %>
<% // Inline blog-card placement: a line reading {{blogcard}} in the
   // description splits the text and the blog-* card renders at the
   // marker (blank lines around it keep the card a raw-HTML block);
   // without a marker the card renders at the bottom. %>
<% var dparts = (item.description && item["blog-url"] && String(item.description).indexOf("blogcard") >= 0) ? String(item.description).split(/[ \t]*\{\{blogcard\}\}[ \t]*\n?/) : null; %>
```
<% if (dparts) { %><% for (var di = 0; di < dparts.length; di++) { %><% if (di) { %>

<div class="feed-bloglink">
<% if (item["blog-image"]) { %><a class="feed-bloglink-thumb" href="<%- item["blog-url"] %>"><img src="<%- item["blog-image"] %>" alt="" loading="lazy"></a><% } %>
<div class="feed-bloglink-main">
<div class="feed-kicker"><%= item["blog-kicker"] || "Carwil without Borders" %></div>
<div class="feed-bloglink-title"><a href="<%- item["blog-url"] %>"><%= item["blog-title"] %></a></div>
<% if (item["blog-dek"]) { %><div class="feed-bloglink-dek"><%= item["blog-dek"] %></div><% } %>
</div>
</div>

<% } %><%= dparts[di] %><% } } else { %>
<%= item.description || "" %><% } %>
```{=html}
<% if (type === "quote") { %>
<div class="feed-quote">
<blockquote>
```
<%- item.quote %>
```{=html}
</blockquote>
```
<% if (item["source-title"] || item["source-author"] || item["source-outlet"] || item["date-read"]) { %>— <%- item["source-title"] || "" %><% if (item["source-author"]) { %>, <%- item["source-author"] %><% } %><% if (item["source-outlet"]) { %>, <%- item["source-outlet"] %><% } %><% if (item["date-read"]) { %>. Read <%- item["date-read"] %><% } %>
```{=html}
<% } %>
<% if (contextHref) { %><p class="feed-quote-context"><a href="<%- contextHref %>">↗ read in context</a></p><% } %>
</div>
<% } %>
<% if (item.image && item.image2) { %>
<div class="feed-image-pair">
<a class="lightbox" href="<%- item.image %>" data-gallery="<%= itemId %>"<% if (item["image-alt"]) { %> data-glightbox="title: <%= String(item["image-alt"]).replace(/[;:]/g, " ") %>"<% } %>><img src="<%- item.image %>"<% if (item["image-alt"]) { %> alt="<%= item["image-alt"] %>"<% } %> loading="lazy"></a>
<a class="lightbox" href="<%- item.image2 %>" data-gallery="<%= itemId %>"<% if (item["image2-alt"]) { %> data-glightbox="title: <%= String(item["image2-alt"]).replace(/[;:]/g, " ") %>"<% } %>><img src="<%- item.image2 %>"<% if (item["image2-alt"]) { %> alt="<%= item["image2-alt"] %>"<% } %> loading="lazy"></a>
</div>
<% } %>
<% if (!item["wide-image"]) { %><% if (showContinue) { %>
<p class="feed-continue"><a href="<%- continueHref %>">Continue reading →</a></p>
<% } %>
<% if (item["blog-url"] && !dparts) { %>
<div class="feed-bloglink">
<% if (item["blog-image"]) { %><a class="feed-bloglink-thumb" href="<%- item["blog-url"] %>"><img src="<%- item["blog-image"] %>" alt="" loading="lazy"></a><% } %>
<div class="feed-bloglink-main">
<div class="feed-kicker"><%= item["blog-kicker"] || "Carwil without Borders" %></div>
<div class="feed-bloglink-title"><a href="<%- item["blog-url"] %>"><%= item["blog-title"] %></a></div>
<% if (item["blog-dek"]) { %><div class="feed-bloglink-dek"><%= item["blog-dek"] %></div><% } %>
</div>
</div>
<% } %><% } %>
</div>
<div class="feed-item-meta">
<div class="feed-meta-label">Posted</div>
<a href="<%- href %>"><%= dateLabel %><% if (item.time) { %>, <%= item.time %><% } %></a>
<% if (thread) { %>
<div class="feed-meta-label">Thread</div>
<% if (templateParams["thread-page"]) { %><span class="feed-thread-link">Part <%= threadPart %> of <%= thread.length %></span><% } else if (templateParams["thread-base"]) { %><a class="feed-thread-link" href="<%- templateParams["thread-base"] + slugTag(item.thread) + ".html" %>" title="View the full thread">Part <%= threadPart %> of <%= thread.length %></a><% } else { %><a class="feed-thread-link" href="<%- threadStart.path %>" title="View this thread from the beginning">Part <%= threadPart %> of <%= thread.length %></a><% } %>
<% } %>
<% var disc = discussList(item); if (disc.length) { %>
<div class="feed-meta-label">Discuss</div>
<div class="feed-discuss">
<% for (const d of disc) { %>
<a href="<%- d %>"><%= hostLabel(d) %> ↗</a>
<% } %>
</div>
<% } %>
<% if (tags.length) { %>
<div class="feed-meta-label">Tags</div>
<div class="feed-tags">
<% for (const t of tags) { %>
<a class="feed-tag" href="<%- templateParams["tag-base"] ? templateParams["tag-base"] + slugTag(t) + ".html" : "?tag=" + slugTag(t) %>" data-tag="<%= slugTag(t) %>"><%= t %></a>
<% } %>
</div>
<% } %>
</div>
<% // wide-image front matter: borderless panoramic strip on its own
   // full-width row (text column + meta column), between the text and
   // the jump/reference links. %>
<% if (item["wide-image"]) { %>
<div class="wide-image" style="--wide-image-width: <%= item["wide-image-width"] || 1600 %>px">
<a class="lightbox" href="<%- item["wide-image"] %>" data-gallery="<%= itemId %>"<% if (item["wide-image-alt"]) { %> data-glightbox="title: <%= String(item["wide-image-alt"]).replace(/[;:]/g, " ") %>"<% } %>><img src="<%- item["wide-image"] %>"<% if (item["wide-image-alt"]) { %> alt="<%= item["wide-image-alt"] %>"<% } %> loading="lazy"></a>
</div>
<div class="feed-item-tail">
<% if (showContinue) { %>
<p class="feed-continue"><a href="<%- continueHref %>">Continue reading →</a></p>
<% } %>
<% if (item["blog-url"] && !dparts) { %>
<div class="feed-bloglink">
<% if (item["blog-image"]) { %><a class="feed-bloglink-thumb" href="<%- item["blog-url"] %>"><img src="<%- item["blog-image"] %>" alt="" loading="lazy"></a><% } %>
<div class="feed-bloglink-main">
<div class="feed-kicker"><%= item["blog-kicker"] || "Carwil without Borders" %></div>
<div class="feed-bloglink-title"><a href="<%- item["blog-url"] %>"><%= item["blog-title"] %></a></div>
<% if (item["blog-dek"]) { %><div class="feed-bloglink-dek"><%= item["blog-dek"] %></div><% } %>
</div>
</div>
<% } %>
</div>
<% } %>
</div>
<% } %>
<% } %>
</div>
<div class="feed-empty d-none">No items match this filter.</div>
```
