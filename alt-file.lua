-- alt-file.lua – supply image alt text from a sidecar text file.
--
-- Two ways to use it:
--   ![](img.png){alt-file="images/micro/foo-alt.txt"}   explicit file
--   ![](img.png)  with sidecar  images/micro/foo-alt.txt
-- (sidecar = image path with its extension replaced by -alt.txt; used
-- automatically when the image has no fig-alt/alt text and the sidecar
-- exists)
--
-- Paths are project-root relative; a leading / is ignored. The alt text
-- file's first line is the alt text (further lines are kept in the toot
-- alt field but collapse on the page, where alt is a single attribute).

local function read_trim(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local c = f:read("*a")
  f:close()
  c = c:gsub("^%s+", ""):gsub("%s+$", "")
  -- Page alt must be a single paragraph: a blank line inside the
  -- attribute makes Quarto emit "Invalid URI" warnings. The full file
  -- still goes to the Mastodon alt field (micro_new.R reads it whole).
  c = c:gsub("\n\n.*$", "")
  return c
end

-- Project root: walk up from the input document's directory until a
-- _quarto.yml turns up. Computed once.
local root_cache = nil
local function project_root()
  if root_cache ~= nil then return root_cache end
  root_cache = false
  local starts = { pandoc.system.get_working_directory() }
  local ok, state = pcall(function() return PANDOC_STATE end)
  if ok and state and state.input_files and state.input_files[1] then
    table.insert(starts, 1, pandoc.path.directory(state.input_files[1]))
  end
  for _, start in ipairs(starts) do
    local cur = start
    for _ = 1, 8 do
      local f = io.open(pandoc.path.join({cur, "_quarto.yml"}), "r")
      if f then
        f:close()
        root_cache = cur
        return root_cache
      end
      local up = pandoc.path.directory(cur)
      if up == cur then break end
      cur = up
    end
  end
  return root_cache
end

-- Try a path as given, with a leading / stripped, and relative to the
-- project root (render cwd is the input file's directory, not the root).
local function resolve(p)
  local cands = { p }
  local stripped = p:gsub("^/", "")
  if stripped ~= p then cands[#cands + 1] = stripped end
  local r = project_root()
  if r then cands[#cands + 1] = pandoc.path.join({r, stripped}) end
  for _, c in ipairs(cands) do
    if read_trim(c) then return c end
  end
  return nil
end

function Image(img)
  local set_alt = function(alt)
    img.attributes["alt"] = alt
    img.attributes["fig-alt"] = alt
  end
  local explicit = img.attributes["alt-file"]
  if explicit then
    local resolved = resolve(explicit)
    local alt = resolved and read_trim(resolved)
    if alt then
      set_alt(alt)
    else
      io.stderr:write("alt-file.lua: cannot read alt file: " .. explicit .. "\n")
    end
    return img
  end
  local has_alt = (img.attributes["alt"] and img.attributes["alt"] ~= "")
      or (img.attributes["fig-alt"] and img.attributes["fig-alt"] ~= "")
  if not has_alt then
    local sidecar = img.src:gsub("%.%w+$", "-alt.txt"):gsub("^/", "")
    local resolved = resolve(sidecar)
    local alt = resolved and read_trim(resolved)
    if alt then set_alt(alt) end
  end
  return img
end
