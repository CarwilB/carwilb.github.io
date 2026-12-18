-- uncite-urls.lua
-- Pandoc parses YAML string values as markdown, so the "@" in a
-- Mastodon profile URL (https://mastodon.online/@Carwil/1234…) in
-- front matter like `discuss:` is read as a citation key, and citeproc
-- warns "citation Carwil/1234 not found". Citation keys in
-- references.bib never contain "/", so any Cite element whose id
-- does is a URL fragment: render it back as plain text. Covers body
-- inlines too, in case a bare @-URL ever lands there.

local function uncite(inlines)
  local changed = false
  for i, el in ipairs(inlines) do
    if el.t == "Cite" then
      local urlish = false
      for _, c in ipairs(el.citations) do
        if c.id and c.id:find("/") then urlish = true end
      end
      if urlish then
        inlines[i] = pandoc.Str(pandoc.utils.stringify(el.content))
        changed = true
      end
    end
  end
  return changed and inlines or nil
end

function Inlines(inlines) return uncite(inlines) end
function MetaInlines(m) return uncite(m) end
