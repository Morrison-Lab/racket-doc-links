--[[
racket-doc-links filter: link the names in Racket and Python code to their
documentation.

- Inline code: `map`, `(map f L)`, `len(xs)` or `math.sqrt` becomes a link
  to the name's definition, in every output format, since a pandoc Link may
  hold Code. Inline code with the class racket or python is read as that
  language. Inline code in a tabset tab titled Racket or Python is read as
  that language, and inline code in an "R" tab is left alone. Other inline
  code with no class is read only as the languages of the page's code
  blocks, in the order they first appear, and links in the first that knows
  the name. So on a page of Racket code, `sum` is not linked to Python's sum.
  On a page with no code block at all it is read as each language in turn,
  Racket first. On a page whose code blocks are all something else, such as
  pseudocode in `text` blocks, only a form in parentheses, such as
  `(cons x lst)`, links, as Racket: a bare `sum` there names a procedure of
  the pseudocode, but nothing else is written `(cons x lst)`.
  Inline code with any other class is left alone, and so is inline code in
  the title of a tab, theorem-type div, proof or callout, custom-callout's
  types included.
- Code blocks: in HTML, each name in a racket or python code block links to
  its definition. Highlighted code cannot hold pandoc links, so this filter
  writes the page's links to a JSON script tag and racket-doc-links.js
  applies them in the browser, as rainbow-parens does for brackets.

What each language counts as a use, a binding or an import is in its
module: racket.lua and python.lua. A name the page binds itself is not
linked anywhere on the page.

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

local function decode(name)
  return pandoc.json.decode(read_file(name), false)
end

-- The languages, in the order unclassed inline code tries them on a page
-- with no code blocks.
local LANGUAGES = {
  dofile(pandoc.path.join({ HERE, "racket.lua" })),
  dofile(pandoc.path.join({ HERE, "python.lua" })),
}
local BY_NAME = {}
for _, lang in ipairs(LANGUAGES) do
  lang.load(decode)
  BY_NAME[lang.name] = lang
end

local function extension_version()
  local version = ("\n" .. read_file("_extension.yml"))
    :match("\nversion:%s*[\"']?([%w.+-]+)")
  if not version then
    fail("no version in _extension.yml")
  end
  return version
end

local function has_class(el, name)
  for _, c in ipairs(el.classes) do
    if c == name then
      return true
    end
  end
  return false
end

-- The language a code element's classes name, or nil.
local function language_of(el)
  for _, c in ipairs(el.classes) do
    if BY_NAME[c] then
      return BY_NAME[c]
    end
  end
  return nil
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

-- State shared by the passes below.
local S = nil       -- settings; nil when the extension is off
local PAGE = {}     -- each language's page state
local CUSTOM = {}   -- the div classes coatless-quarto/custom-callout makes callouts
local ORDER = {}    -- the languages in the order unclassed inline code tries them
local HAS_CODE = false -- whether the page has a code block of any kind
for _, lang in ipairs(LANGUAGES) do
  PAGE[lang.name] = lang.page()
end

local function try_order(text)
  if #ORDER > 0 then
    return ORDER
  end
  if not HAS_CODE then
    return LANGUAGES
  end
  -- Every block is something else, such as pseudocode.
  if text:match("^%(") then
    return { BY_NAME.racket }
  end
  return {}
end

local LINK_CLASS = "racket-doc-link" -- every link this filter makes

local function link(code, lang)
  local name, url = lang.inline_link(PAGE[lang.name], code.text)
  if not url then
    return nil
  end
  return pandoc.Link({ code }, url,
    name .. " in the " .. lang.label .. " documentation",
    { class = LINK_CLASS .. " " .. lang.name .. "-doc-link" })
end

-- Link inline code read as one language, or as each in `order`.
local function link_code(code, order)
  for _, lang in ipairs(order) do
    local l = link(code, lang)
    if l then
      return l
    end
  end
  return nil
end

-- Take this filter's links back off, or relink their code as `lang`.
local function relink(blocks, lang)
  return blocks:walk({
    Link = function(el)
      if has_class(el, LINK_CLASS) then
        local code = el.content[1]
        if lang and #el.content == 1 and code.t == "Code" then
          return link(code, lang) or code
        end
        return el.content
      end
    end,
  })
end

-- Link the unclassed code of a tab read as `lang`: relink what already has a
-- link, and link the rest. Top-down, so code inside a link the author wrote
-- is not reached.
local function link_tab(blocks, lang)
  return relink(blocks, lang):walk({
    traverse = "topdown",
    Link = function(el)
      return el, false
    end,
    Code = function(el)
      if #el.classes == 0 then
        return link(el, lang), false -- do not go into the new link
      end
    end,
  })
end

-- Pass 1: read the settings and the page's code.
local collect = {
  traverse = "topdown",
  Meta = function(meta)
    S = settings(meta)
    local custom = meta["custom-callout"]
    CUSTOM = type(custom) == "table" and custom or {}
  end,
  -- With `code-tools: true`, Quarto adds the page's own source as a hidden
  -- code block. It is not one of the page's code blocks, so skip it.
  Div = function(el)
    if has_class(el, "quarto-embedded-source-code") then
      return el, false
    end
  end,
  CodeBlock = function(el)
    HAS_CODE = true
    local lang = language_of(el)
    if lang then
      lang.read_block(PAGE[lang.name], el.text)
      local seen = false
      for _, l in ipairs(ORDER) do
        seen = seen or l == lang
      end
      if not seen then
        ORDER[#ORDER + 1] = lang
      end
    end
  end,
}

-- A handler for a Quarto node whose title is its field `field`: takes this
-- filter's links back off the title. A link the author wrote there stays.
local function unlink_title(field)
  return function(el)
    local title = el[field]
    if title == nil or type(title) == "string" then
      return nil
    end
    el[field] = relink(title, nil)
    return el
  end
end

-- The same for a div that coatless-quarto/custom-callout turns into a callout,
-- which it may do after this filter: its title is then still the heading that
-- opens the div.
local function unlink_custom_title(div)
  local first = div.content[1]
  if first == nil or first.t ~= "Header" then
    return nil
  end
  for _, class in ipairs(div.classes) do
    if CUSTOM[class] then
      first.content = relink(pandoc.Inlines(first.content), nil)
      div.content[1] = first
      return div
    end
  end
  return nil
end

-- Pass 2: link inline code. The walk is bottom-up, so a node is seen after
-- its contents: a tabset's R tab gets its links taken back off, its Racket or
-- Python tab gets its unclassed code linked as that language, and the title of
-- a tab or div gets its links taken back off.
local inline = {
  Code = function(el)
    if S == nil or not S.inline then
      return nil
    end
    if #el.classes == 0 then
      return link_code(el, try_order(el.text))
    end
    local lang = language_of(el)
    return lang and link(el, lang)
  end,
  -- Code already inside a link keeps that link only.
  Link = function(el)
    if not has_class(el, LINK_CLASS) then
      el.content = pandoc.Inlines(el.content):walk({
        Link = function(inner)
          if has_class(inner, LINK_CLASS) then
            return inner.content
          end
        end,
      })
      return el
    end
  end,
  Tabset = function(tabset)
    if S == nil or not S.inline then
      return nil
    end
    for _, tab in ipairs(tabset.tabs) do
      local title = pandoc.utils.stringify(tab.title):lower()
      if title == "r" then
        tab.content = relink(tab.content, nil)
      elseif BY_NAME[title] then
        tab.content = link_tab(tab.content, BY_NAME[title])
      end
      -- A tab's title is itself a link, which cannot hold another.
      tab.title = relink(tab.title, nil)
    end
    return tabset
  end,
  Theorem = unlink_title("name"),
  Proof = unlink_title("name"), -- remarks and solutions are Proof nodes too
  Callout = unlink_title("title"),
  Div = unlink_custom_title,
}

-- Pass 3: hand the code-block links of this page to the browser script.
local blocks = {
  Pandoc = function(doc)
    if S == nil or not S.blocks or not quarto.doc.is_format("html") then
      return nil
    end
    local map = {}
    local any = false
    for _, lang in ipairs(LANGUAGES) do
      local links = lang.block_links(PAGE[lang.name])
      if next(links) then
        map[lang.name] = links
        any = true
      end
    end
    if not any then
      return nil
    end
    -- "</" cannot end the script tag early.
    local json = pandoc.json.encode(map):gsub("</", "<\\/")
    quarto.doc.include_text("in-header",
      '<script type="application/json" id="racket-doc-links-map">'
      .. json .. "</script>")
    quarto.doc.add_html_dependency({
      name = "racket-doc-links",
      version = extension_version(),
      scripts = {
        { path = "racket-doc-links-racket.js", afterBody = true },
        { path = "racket-doc-links-python.js", afterBody = true },
        { path = "racket-doc-links.js", afterBody = true },
      },
      stylesheets = { "racket-doc-links.css" },
    })
  end,
}

return { collect, inline, blocks }
