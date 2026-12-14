-- thread-nav.lua
-- Injects a thread navigation block at the top of micro post pages that
-- declare `thread: <name>` in front matter: "Thread: <name> · Part N of M"
-- with earlier/later links, matching the chips on the feed page. Thread
-- membership is built at render time by scanning micro/*.qmd and
-- feed-pulls/*.yml. NOTE: with freeze: auto, adding a thread member does
-- not re-render its thread-mates — run `quarto render --force micro` (or
-- use micro_new(), which creates the thread page) after adding members.

local function exists(path)
  local f = io.open(path, "r")
  if f then f:close() return true end
  return false
end

local function dirname(p)
  local d = p:match("^(.*)[/\\][^/\\]*$")
  return d or "."
end

local function basename(p)
  return p:match("([^/\\]+)$") or p
end

local function find_project_dir(start_dir)
  local dir = start_dir
  while dir do
    if exists(dir .. "/_quarto.yml") then return dir end
    local parent = dir:match("^(.*)[/\\][^/\\]+$")
    if not parent or parent == dir then return nil end
    dir = parent
  end
  return nil
end

local function list_dir(dir)
  local names = {}
  local p = io.popen('ls -1 "' .. dir .. '" 2>/dev/null')
  if p then
    for line in p:lines() do names[#names + 1] = line end
    p:close()
  end
  return names
end

local function trim(s) return (s:gsub("^%s*(.-)%s*$", "%1")) end

local function unquote(s)
  s = trim(s)
  return (s:gsub('^"(.*)"$', "%1"))
end

local function parse_front_matter(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local content = f:read("*a")
  f:close()
  -- qmd files carry front matter between --- fences; feed-pulls/*.yml
  -- files are plain flat YAML.
  local fm = content:match("^%-%-%-\n(.-)\n%-%%-")
  if not fm then fm = content end
  local meta = {}
  for _, field in ipairs({ "date", "time", "title", "thread", "type", "path" }) do
    local v = fm:match("\n" .. field .. ":%s*([^\n]+)") or fm:match("^" .. field .. ":%s*([^\n]+)")
    if v then meta[field] = unquote(v) end
  end
  return meta
end

local function slugify(s)
  s = s:lower()
  s = s:gsub("[^a-z0-9]+", "-")
  s = s:gsub("^-+", "")
  s = s:gsub("-+$", "")
  return s
end

-- "6:45 pm" -> minutes since midnight (defaults to noon when absent)
local function time_minutes(t)
  if not t then return 12 * 60 end
  local h, m, pm = t:match("(%d+):(%d+)%s*([ap]m)")
  if not h then return 12 * 60 end
  h = tonumber(h) % 12
  if pm == "pm" then h = h + 12 end
  return h * 60 + tonumber(m)
end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun",
  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function format_date(iso)
  local y, mo, d = iso:match("^(%d%d%d%d)-(%d%d)-(%d%d)")
  if not y then return iso end
  return tonumber(d) .. " " .. MONTHS[tonumber(mo)] .. " " .. y
end

local function public_url(rel_path, meta)
  if rel_path:match("^micro/") then
    return "/micro/" .. basename(rel_path):gsub("%.qmd$", ".html")
  elseif rel_path:match("^feed-pulls/") then
    local p = meta.path or ""
    if p:match("^https?://") then return p end
    -- e.g. "../posts/naza.qmd" -> "/posts/naza.html"
    local norm = p:gsub("^%.%./", ""):gsub("^%./", "")
    return "/" .. norm:gsub("%.qmd$", ".html")
  end
  return "/"
end

local function scan_threads(project_dir)
  local threads = {}
  local specs = { { "micro", "%.qmd$" }, { "feed-pulls", "%.yml$" } }
  for _, spec in ipairs(specs) do
    local d = project_dir .. "/" .. spec[1]
    for _, name in ipairs(list_dir(d)) do
      if name:match(spec[2]) then
        local rel = spec[1] .. "/" .. name
        local meta = parse_front_matter(d .. "/" .. name)
        if meta and meta.thread then
          local label = meta.title
          if not label or label == "" then
            label = format_date(meta.date or "")
            if meta.time then label = label .. ", " .. meta.time end
          end
          threads[meta.thread] = threads[meta.thread] or {}
          table.insert(threads[meta.thread], {
            file = name,
            url = public_url(rel, meta),
            label = label,
            sortkey = (meta.date or "") .. string.format("%04d", time_minutes(meta.time)),
          })
        end
      end
    end
  end
  for _, members in pairs(threads) do
    table.sort(members, function(a, b) return a.sortkey < b.sortkey end)
  end
  return threads
end

function Pandoc(doc)
  if not doc.meta.thread then return nil end
  local thread_name = pandoc.utils.stringify(doc.meta.thread)

  -- Quarto renders through a temp markdown file, so the real source name
  -- and project dir come from environment variables it sets per document.
  local current = os.getenv("QUARTO_DOCUMENT_FILE")
  local project_dir = os.getenv("QUARTO_PROJECT_ROOT")
  if not project_dir then
    local pwd = io.popen("pwd 2>/dev/null")
    if pwd then project_dir = trim(pwd:read("*l") or "") pwd:close() end
  end
  if not current or not project_dir then return nil end

  local members = scan_threads(project_dir)[thread_name] or {}
  local idx = nil
  for i, m in ipairs(members) do
    if m.file == current then idx = i break end
  end

  local blocks = {}
  local title_line = {
    pandoc.Strong("Thread: "),
    pandoc.Link(thread_name, "/threads/" .. slugify(thread_name) .. ".html"),
  }
  if idx then
    table.insert(title_line, pandoc.Str(" · Part " .. idx .. " of " .. #members))
  end
  table.insert(blocks, pandoc.Para(title_line))

  if idx then
    local bits = {}
    if idx > 1 then
      local prev = members[idx - 1]
      table.insert(bits, pandoc.Link("← earlier: " .. prev.label, prev.url))
    end
    if idx < #members then
      local nxt = members[idx + 1]
      if #bits > 0 then table.insert(bits, pandoc.Str(" · ")) end
      table.insert(bits, pandoc.Link("later: " .. nxt.label .. " →", nxt.url))
    end
    if #bits > 0 then table.insert(blocks, pandoc.Para(bits)) end
  end

  local nav = pandoc.Div(blocks, pandoc.Attr("", { "thread-nav" }, {}))
  table.insert(doc.blocks, 1, nav)
  return doc
end
