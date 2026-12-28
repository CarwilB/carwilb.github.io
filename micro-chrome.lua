-- micro-chrome.lua
-- Standalone chrome for micro post pages (front matter type: note|quote):
-- a horizontal top bar — "Carwil.net" left, main sections right with Feed
-- highlighted in the feed accent — and a right-hand rail with the posted
-- date, tags, and links to the feed and the month archive. Micro pages
-- render without the site sidebar, so this is their only navigation.
-- Runs after thread-nav.lua, whose navigation stays at the top of the
-- main column.

local MONTHS = { "January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December" }

local function stringify(v)
  if v == nil then return "" end
  return pandoc.utils.stringify(v)
end

local function esc(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function slugify(s)
  s = s:lower()
  s = s:gsub("[^a-z0-9]+", "-")
  s = s:gsub("^-+", "")
  s = s:gsub("-+$", "")
  return s
end

-- Quarto hands meta.date over already formatted ("June 1, 2026"); ISO
-- strings are accepted too. Returns y, m, d or nil.
local function parse_date(s)
  local y, mo, d = s:match("^(%d%d%d%d)-(%d%d)-(%d%d)")
  if y then return y, mo, d end
  local name, day, yr = s:match("^([A-Za-z]+)%s+(%d+),%s*(%d+)")
  if name then
    for i, full in ipairs(MONTHS) do
      if full:lower():sub(1, 3) == name:lower():sub(1, 3) then
        return yr, string.format("%02d", i), string.format("%02d", tonumber(day))
      end
    end
  end
  return nil
end

local function format_date(iso)
  local y, mo, d = parse_date(iso)
  if not y then return iso end
  return tonumber(d) .. " " .. MONTHS[tonumber(mo)]:sub(1, 3) .. " " .. y
end

local TOPBAR = [[<header class="micro-topbar">
<a class="micro-topbar-brand" href="/index.html">Carwil.net</a>
<nav class="micro-topbar-nav">
<a class="micro-topbar-current" href="/feed.html">Feed</a>
<a href="/index.html#posts">Posts</a>
<a href="/index.html#teaching-notes">Teaching Notes</a>
<a href="/talks.html">Talks</a>
<a href="/pubs.html">Publications</a>
</nav>
</header>]]

function Pandoc(doc)
  local item_type = stringify(doc.meta.type)
  if item_type ~= "note" and item_type ~= "quote" then return nil end
  local date = stringify(doc.meta.date)
  local y, mo, _ = parse_date(date)
  if not y then return nil end
  local ym = y .. "-" .. mo
  local time = stringify(doc.meta.time)
  local posted = format_date(date)
  if time ~= "" then posted = posted .. ", " .. esc(time) end

  -- Browser-tab title: the item's title, or the date ("4 Dec 2026")
  -- for title-less items. Overrides the project-level pagetitle
  -- template, which would append the site name.
  local page_title = stringify(doc.meta.title)
  if page_title == "" then page_title = format_date(date) end
  doc.meta.pagetitle = page_title

  -- The rail is a DIV, not an <aside>: Quarto's margin-note CSS places
  -- every aside:not(.footnotes):not(.sidebar) into the page's margin
  -- track with !important, which wrecks the micro layout.
  local parts = {
    '<div class="micro-meta">',
    '<div class="feed-meta-label">Posted</div>',
    '<div class="micro-posted">' .. posted .. "</div>",
  }
  local cats = doc.meta.categories
  if cats and #cats > 0 then
    local chips = {}
    for _, c in ipairs(cats) do
      local label = stringify(c)
      chips[#chips + 1] = '<a class="feed-tag micro-tag" href="/tags/' ..
        slugify(label) .. '.html">' .. esc(label) .. "</a>"
    end
    parts[#parts + 1] = '<div class="feed-meta-label">Tags</div>'
    parts[#parts + 1] = '<div class="feed-tags">' .. table.concat(chips) .. "</div>"
  end
  parts[#parts + 1] = '<div class="feed-meta-label">Browse</div>'
  parts[#parts + 1] = '<a href="/feed.html">The whole feed</a>'
  parts[#parts + 1] = '<a href="/months/' .. ym .. '.html">' ..
    MONTHS[tonumber(ym:sub(6, 7))] .. " " .. ym:sub(1, 4) .. "</a>"
  parts[#parts + 1] = "</div>"
  local aside = table.concat(parts, "\n")

  -- Quote items keep the quotation in front matter (the feed reads it
  -- from the listing data); the standalone page has to render it here,
  -- after the body, which usually introduces it. Attribution is parsed
  -- as markdown so italics in source-title survive.
  local quote_text = stringify(doc.meta.quote)
  if quote_text ~= "" then
    local bits = {}
    for _, k in ipairs({ "source-title", "source-author", "source-outlet" }) do
      local v = stringify(doc.meta[k])
      if v ~= "" then bits[#bits + 1] = v end
    end
    local attr_md = "— " .. table.concat(bits, ", ")
    local read = stringify(doc.meta["date-read"])
    if read ~= "" then attr_md = attr_md .. ". Read " .. read end
    local attr_inlines = {}
    for _, b in ipairs(pandoc.read(attr_md, "markdown").blocks) do
      if b.content then
        for _, inl in ipairs(b.content) do attr_inlines[#attr_inlines + 1] = inl end
      end
    end
    local quote_blocks = {
      pandoc.BlockQuote({ pandoc.Para(pandoc.Str(quote_text)) }),
      pandoc.Para(attr_inlines),
    }
    local ctx = stringify(doc.meta["context-url"])
    if ctx ~= "" then
      quote_blocks[#quote_blocks + 1] = pandoc.Div(
        { pandoc.Para({ pandoc.Link("↗ read in context", ctx) }) },
        pandoc.Attr("", { "feed-quote-context" }, {}))
    end
    doc.blocks[#doc.blocks + 1] = pandoc.Div(quote_blocks,
      pandoc.Attr("", { "micro-quote", "feed-quote" }, {}))
  end

  -- Horizontal card linking to a related blog post (blog-* front
  -- matter), mirroring the feed listing's .feed-bloglink block.
  local blog_url = stringify(doc.meta["blog-url"])
  if blog_url ~= "" then
    local btitle = stringify(doc.meta["blog-title"])
    local bdek = stringify(doc.meta["blog-dek"])
    local bimg = stringify(doc.meta["blog-image"])
    local bkick = stringify(doc.meta["blog-kicker"])
    if bkick == "" then bkick = "Carwil without Borders" end
    local card = { '<div class="feed-bloglink">' }
    if bimg ~= "" then
      card[#card + 1] = '<a class="feed-bloglink-thumb" href="' .. blog_url ..
        '"><img src="' .. bimg .. '" alt="" loading="lazy"></a>'
    end
    card[#card + 1] = '<div class="feed-bloglink-main">'
    card[#card + 1] = '<div class="feed-kicker">' .. esc(bkick) .. "</div>"
    card[#card + 1] = '<div class="feed-bloglink-title"><a href="' .. blog_url ..
      '">' .. esc(btitle) .. "</a></div>"
    if bdek ~= "" then
      card[#card + 1] = '<div class="feed-bloglink-dek">' .. esc(bdek) .. "</div>"
    end
    card[#card + 1] = "</div></div>"
    local card_block = pandoc.RawBlock("html", table.concat(card, "\n"))
    -- Inline placement: a body paragraph reading exactly {{blogcard}}
    -- is replaced by the card; with no marker it lands at the end.
    local placed = false
    for bi, blk in ipairs(doc.blocks) do
      if blk.t == "Para" and pandoc.utils.stringify(blk) == "{{blogcard}}" then
        doc.blocks[bi] = card_block
        placed = true
        break
      end
    end
    if not placed then
      doc.blocks[#doc.blocks + 1] = card_block
    end
  end

  -- Keep the {{blogcard}} marker out of meta descriptions (og/twitter
  -- cards read them verbatim).
  local mdesc = stringify(doc.meta.description)
  if mdesc ~= "" and mdesc:find("blogcard", 1, true) then
    local clean = mdesc:gsub("%s*%{%{blogcard%}%}%s*", " "):gsub("%s+", " ")
    doc.meta.description = pandoc.MetaInlines({ pandoc.Str(clean) })
  end

  -- wide-image front matter is NOT rendered on the standalone page:
  -- the strip belongs to the feed listing only. Include images in the
  -- body with a plain `::: {.wide-image}` fenced div (no column class:
  -- Quarto's layout post-processor would add page-columns to main and
  -- break this chrome grid).
  local main = pandoc.Div(doc.blocks, pandoc.Attr("", { "micro-main" }, {}))
  doc.blocks = {
    pandoc.RawBlock("html", TOPBAR),
    pandoc.Div(
      { main, pandoc.RawBlock("html", aside) },
      pandoc.Attr("", { "micro-layout" }, {})
    ),
  }
  return doc
end
