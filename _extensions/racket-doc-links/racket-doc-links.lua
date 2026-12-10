--[[
racket-doc-links filter: link Racket identifiers to the Racket documentation.

- Inline code: `map`, or `(map f L)`, becomes a link to the definition of
  `map` in the Racket Reference, in every output format, since a pandoc Link
  may hold Code. Inline code in a tabset's "R" tab is left alone, and so is
  inline code with a class other than racket.
- Code blocks: in HTML, each identifier of a racket code block links to its
  definition. Highlighted code cannot hold pandoc links, so this filter
  writes the page's links to a JSON script tag and racket-doc-links.js
  applies them in the browser, as rainbow-parens does for brackets.

A name the page binds itself (with define, lambda, let and the like) is not
linked anywhere on the page: the racket engine replays a page's chunks in
order, so such a name means the page's own definition, not the built-in.
The binders are found by patterns, not by expanding the code, so this is
page-wide: a chunk that uses the built-in before a later chunk rebinds the
name loses its link too, and a `[name ...]` cond or match clause counts as a
binding (except `else`).

The identifier -> URL table, racket-doc-links.json, is built by
tools/build-map.rkt in https://github.com/Morrison-Lab/racket-doc-links
from Racket's own documentation index, and tools/check-map.py there checks
every URL against an installed copy of the documentation.

Settings, in document or project metadata (all optional):

  racket-doc-links:
    inline: true   # link inline code (default true)
    blocks: true   # link code blocks in HTML (default true)

`racket-doc-links: false` turns the extension off for a page.
]]

local function fail(message)
  io.stderr:write("racket-doc-links: " .. message .. "\n")
  os.exit(1)
end

local HERE = pandoc.path.directory(PANDOC_SCRIPT_FILE)

local function read_file(name)
  local path = pandoc.path.join({ HERE, name })
  local file = io.open(path, "r")
  if not file then
    fail("cannot read " .. path)
  end
  local text = file:read("a")
  file:close()
  return text
end

local MAP = pandoc.json.decode(read_file("racket-doc-links.json"), false)

local function extension_version()
  local version = ("\n" .. read_file("_extension.yml"))
    :match("\nversion:%s*[\"']?([%w.+-]+)")
  if not version then
    fail("no version in _extension.yml")
  end
  return version
end

-- A Racket identifier: anything up to a delimiter.
local IDENT = "[^%s%(%)%[%]{}\",'`;|]+"

local function has_class(el, name)
  for _, c in ipairs(el.classes) do
    if c == name then
      return true
    end
  end
  return false
end

local function is_racket_block(el)
  return has_class(el, "racket")
end

-- Names a code text binds: define, lambda, let bindings, struct.
local function add_binders(text, bound)
  local function add_params(params)
    for name in params:gmatch(IDENT) do
      if name ~= "." and not name:match("^#:") then
        bound[name] = true
      end
    end
  end
  for name, params in text:gmatch("%(define%s+%((" .. IDENT .. ")([^%)]*)%)") do
    bound[name] = true
    add_params(params)
  end
  for name in text:gmatch("%(define%s+(" .. IDENT .. ")") do
    bound[name] = true
  end
  for _, word in ipairs({ "lambda", "λ" }) do
    for params in text:gmatch("%(" .. word .. "%s+%(([^%)]*)%)") do
      add_params(params)
    end
    for name in text:gmatch("%(" .. word .. "%s+(" .. IDENT .. ")") do
      bound[name] = true
    end
  end
  -- let-style bindings [name expr], and named let.
  for name in text:gmatch("%[(" .. IDENT .. ")%s") do
    -- [else ...] ends a cond or case, it binds nothing.
    if name ~= "else" then
      bound[name] = true
    end
  end
  for name in text:gmatch("%(let%*?%s+(" .. IDENT .. ")%s") do
    bound[name] = true
  end
  for name in text:gmatch("%(struct%s+(" .. IDENT .. ")") do
    bound[name] = true
  end
end

local function settings(meta)
  local raw = meta["racket-doc-links"]
  if raw == false then
    return nil
  end
  local s = { inline = true, blocks = true }
  if raw == nil or raw == true then
    return s
  end
  if pandoc.utils.type(raw) ~= "table" then
    fail("expected true, false or a table of settings")
  end
  for key, value in pairs(raw) do
    if s[key] == nil then
      fail("unknown setting `" .. tostring(key) .. "`; expected inline or blocks")
    end
    if value ~= true and value ~= false then
      fail("`" .. key .. "` must be true or false")
    end
    s[key] = value
  end
  return s
end

local function url_for(name, bound)
  if bound[name] then
    return nil
  end
  local url = MAP[name]
  if type(url) ~= "string" then
    return nil
  end
  return url
end

-- The identifier an inline code names: all of it, or the head of a form.
local function inline_name(text)
  if text:match("^" .. IDENT .. "$") then
    return text
  end
  return text:match("^%((" .. IDENT .. ")")
end

-- State shared by the passes below.
local S = nil       -- settings; nil when the extension is off
local BOUND = {}    -- names the page binds itself
local USED = {}     -- names that appear in the page's racket code blocks

local function unlink(blocks)
  return blocks:walk({
    Link = function(el)
      if has_class(el, "racket-doc-link") then
        return el.content
      end
    end,
  })
end

-- Pass 1: read the settings and the page's racket code.
local collect = {
  Meta = function(meta)
    S = settings(meta)
  end,
  CodeBlock = function(el)
    if is_racket_block(el) then
      add_binders(el.text, BOUND)
      for name in el.text:gmatch(IDENT) do
        USED[name] = true
      end
    end
  end,
}

-- Pass 2: link inline code. The walk is bottom-up, so a tabset is seen after
-- its contents: its R tab gets its links taken back off.
local inline = {
  Code = function(el)
    if S == nil or not S.inline then
      return nil
    end
    if #el.classes > 0 and not has_class(el, "racket") then
      return nil
    end
    local name = inline_name(el.text)
    local url = name and url_for(name, BOUND)
    if not url then
      return nil
    end
    return pandoc.Link({ el }, url, name .. " in the Racket documentation",
      { class = "racket-doc-link" })
  end,
  -- Code already inside a link keeps that link only.
  Link = function(el)
    if not has_class(el, "racket-doc-link") then
      el.content = pandoc.Inlines(el.content):walk({
        Link = function(inner)
          if has_class(inner, "racket-doc-link") then
            return inner.content
          end
        end,
      })
      return el
    end
  end,
  Tabset = function(tabset)
    for _, tab in ipairs(tabset.tabs) do
      if pandoc.utils.stringify(tab.title):lower() == "r" then
        tab.content = unlink(tab.content)
      end
    end
    return tabset
  end,
}

-- Pass 3: hand the code-block links of this page to the browser script.
local blocks = {
  Pandoc = function(doc)
    if S == nil or not S.blocks or not quarto.doc.is_format("html") then
      return nil
    end
    local links = {}
    local any = false
    for name in pairs(USED) do
      local url = url_for(name, BOUND)
      if url then
        links[name] = url
        any = true
      end
    end
    if not any then
      return nil
    end
    -- "</" cannot end the script tag early.
    local json = pandoc.json.encode(links):gsub("</", "<\\/")
    quarto.doc.include_text("in-header",
      '<script type="application/json" id="racket-doc-links-map">'
      .. json .. "</script>")
    quarto.doc.add_html_dependency({
      name = "racket-doc-links",
      version = extension_version(),
      scripts = { { path = "racket-doc-links.js", afterBody = true } },
      stylesheets = { "racket-doc-links.css" },
    })
  end,
}

return { collect, inline, blocks }
