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
The filter reads each block with a small reader (comments, strings and
character literals are not code) and takes the names bound by these forms:
define, define-syntax, define-syntax-rule, define/contract, define-values,
lambda, case-lambda, let, let*, letrec, letrec* (named let too),
let-values, let*-values, letrec-values, letrec-syntaxes+values, let/ec,
let/cc, for, for* and the for/ and for*/ forms (not the /derived ones),
struct and define-struct. It does not expand macros, so a name bound by any
other form, such as a match pattern or another define- form, still links.
Quoted and quasiquoted data and vectors bind nothing, even in an unquote.
Here-strings and escaped identifiers (|a b|) are not read. This is
page-wide: a chunk that uses the built-in before a later chunk rebinds the
name loses its link too.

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

-- A small Racket reader: enough of the syntax to tell code from comments,
-- strings and character literals, and to see which names a form binds.
-- It returns the top-level datums of `text`. A datum is one of
--   { list = { datum, ... } }   a parenthesized, bracketed or braced form
--   { sym = "name" }            an identifier (or a number: the table has none)
--   { quote = datum }           'x, `x, ,x, ,@x, #'x
--   { kw = "#:name" }           a keyword
--   {}                          a string, character literal or other token
-- Comments (; ..., #| ... |# nested, and #; datum) are skipped.
local DELIM = "[%s%(%)%[%]{}\",'`;|]"
local OPEN = { ["("] = true, ["["] = true, ["{"] = true }
local CLOSE = { [")"] = true, ["]"] = true, ["}"] = true }

local function fold_case(d)
  if d.sym then
    d.sym = d.sym:lower()
  end
  for _, x in ipairs(d.list or {}) do
    fold_case(x)
  end
  if d.quote then
    fold_case(d.quote)
  end
  return d
end

local function read_datums(text)
  local i, n = 1, #text
  local read

  local function skip_atmosphere()
    while i <= n do
      local c, two = text:sub(i, i), text:sub(i, i + 1)
      if c:match("%s") then
        i = i + 1
      elseif c == ";" then
        i = (text:find("\n", i, true) or n) + 1
      elseif two == "#|" then
        local depth = 1
        i = i + 2
        while i <= n and depth > 0 do
          local t = text:sub(i, i + 1)
          if t == "|#" then
            depth, i = depth - 1, i + 2
          elseif t == "#|" then
            depth, i = depth + 1, i + 2
          else
            i = i + 1
          end
        end
      elseif two == "#;" then
        i = i + 2
        read()
      else
        return
      end
    end
  end

  -- The next datum, or nil at the end of the text or before a closer.
  function read()
    skip_atmosphere()
    if i > n then
      return nil
    end
    local c, two = text:sub(i, i), text:sub(i, i + 1)
    if CLOSE[c] then
      return nil
    end
    if OPEN[c] or two == "#(" or two == "#[" then
      i = i + (OPEN[c] and 1 or 2)
      local items = {}
      while true do
        local d = read()
        if d == nil then
          i = i + 1 -- the closer, or past the end
          break
        end
        items[#items + 1] = d
      end
      if c == "#" then
        return { quote = { list = items } } -- a vector is data, not code
      end
      return { list = items }
    end
    if c == '"' then
      i = i + 1
      while i <= n and text:sub(i, i) ~= '"' do
        i = i + (text:sub(i, i) == "\\" and 2 or 1)
      end
      i = i + 1
      return {}
    end
    if two == "#\\" then
      -- #\a, #\; or #\space: one character, and a name such as space or
      -- u0041 only when that character is a letter.
      local first = text:sub(i + 2, i + 2)
      i = i + 3
      while first:match("%a") and i <= n and text:sub(i, i):match("%w") do
        i = i + 1
      end
      return {}
    end
    if c == "'" or c == "`" or c == "," or two == "#'" or two == "#`" or two == "#," then
      i = i + (c == "#" and 2 or 1)
      if text:sub(i - 1, i - 1) == "," and text:sub(i, i) == "@" then
        i = i + 1
      end
      return { quote = read() or {} }
    end
    local j = i
    while j <= n and not text:sub(j, j):match(DELIM) do
      j = j + 1
    end
    if j == i then
      j = i + 1 -- a lone delimiter such as |
    end
    local token = text:sub(i, j - 1)
    i = j
    if token == "#cs" then
      return read() or {} -- a case-sensitivity prefix: the datum is code
    end
    if token == "#ci" then
      return fold_case(read() or {}) -- #ci(DEFINE X 1) is (define x 1)
    end
    if token == "#&" or (OPEN[text:sub(i, i)] and (token:match("^#hash")
        or token == "#s" or token:match("^#f[lx]") or token:match("^#%d+$"))) then
      return { quote = read() or {} } -- #&box, #hash(..), #s(..), #3(..): data
    end
    if token:sub(1, 1) == "#" and text:sub(i, i) == '"' then
      read() -- #"bytes", #rx"...", #px"...": the string is part of the token
      return {}
    end
    if token:sub(1, 2) == "#:" then
      return { kw = token }
    end
    if token:sub(1, 1) == "#" or token:match(DELIM) then
      return {}
    end
    return { sym = token }
  end

  local datums = {}
  while i <= n do
    local d = read()
    if d then
      datums[#datums + 1] = d
    else
      i = i + 1 -- a stray closer, or trailing atmosphere
    end
  end
  return datums
end

-- Every identifier in a datum, quoted data included.
local function add_uses(d, used)
  if d.sym then
    used[d.sym] = true
  elseif d.quote then
    add_uses(d.quote, used)
  elseif d.list then
    for _, x in ipairs(d.list) do
      add_uses(x, used)
    end
  end
end

local function bind(d, bound)
  if d and d.sym and d.sym ~= "." then
    bound[d.sym] = true
  end
end

-- A lambda or define formals list: x, (x y . rest), (x [y 1] #:k [z 2]).
local function bind_formals(d, bound)
  if not d then
    return
  end
  bind(d, bound)
  local after_dot = false
  for _, x in ipairs(d.list or {}) do
    bind(x, bound)
    if x.list and after_dot then
      bind_formals(x, bound) -- (x . (y z)) is (x y z)
    elseif x.list then
      bind(x.list[1], bound) -- [y default]: the default is a use
    end
    after_dot = x.sym == "."
  end
end

-- Every name in a syntax-rules pattern, nested lists included.
local function bind_pattern(d, bound)
  if d.sym and d.sym ~= "..." and d.sym ~= "_" then
    bind(d, bound)
  end
  for _, x in ipairs(d.list or {}) do
    bind_pattern(x, bound)
  end
end

-- define's header: f, (f x y), or curried ((f x) y).
local function bind_header(d, bound)
  if not d then
    return
  end
  if d.sym then
    bind(d, bound)
  elseif d.list then
    bind_header(d.list[1], bound)
    bind_formals({ list = { table.unpack(d.list, 2) } }, bound)
  end
end

-- A let or for binding list: ([x e] (y e) [(a b) e] #:when e ...).
-- Clause keywords that take no argument, and ones whose argument is a name
-- the form binds (for/foldr). Any other keyword takes one expression.
local NO_ARG_KEYWORDS = { ["#:delay"] = true }
local NAMING_KEYWORDS = { ["#:delay-as"] = true }

local function bind_clauses(d, bound)
  local items = d and d.list or {}
  local k = 1
  while k <= #items do
    local x = items[k]
    if x.kw then
      if NAMING_KEYWORDS[x.kw] then
        bind(items[k + 1], bound)
      end
      if not NO_ARG_KEYWORDS[x.kw] then
        k = k + 1 -- #:when e: e is an expression
      end
    elseif x.sym then
      bind(x, bound) -- for/lists result names
    elseif x.list then
      local head = x.list[1]
      bind(head, bound)
      if head and head.list then
        for _, y in ipairs(head.list) do
          bind(y, bound) -- let-values formals
        end
      end
    end
    k = k + 1
  end
end

local QUOTE_FORMS = { quote = true, quasiquote = true, syntax = true,
  quasisyntax = true, ["quote-syntax"] = true }

-- The define forms whose second item is a define-style header.
local DEFINE_FORMS = { define = true, ["define-syntax"] = true,
  ["define-syntax-rule"] = true, ["define/contract"] = true }

local LET_FORMS = {}
for _, name in ipairs({ "let", "let*", "letrec", "letrec*", "let-values",
    "let*-values", "letrec-values" }) do
  LET_FORMS[name] = true
end

-- Struct options that name something the struct defines.
local NAMING_OPTIONS = { ["#:constructor-name"] = true,
  ["#:extra-constructor-name"] = true, ["#:name"] = true,
  ["#:extra-name"] = true }

-- (struct name [super] (field ...) option ...), or define-struct with
-- (name super): binds the type name, name?, struct:name, each name-field and
-- set-name-field!, make-name for define-struct, and the names the naming
-- options give. Options take different numbers of arguments, so each runs to
-- the next keyword.
local function bind_struct(items, bound, is_define_struct)
  local name_d = items[2]
  if name_d and name_d.list then
    name_d = name_d.list[1]
  end
  local name = name_d and name_d.sym
  if not name then
    return
  end
  local k = 3
  if items[k] and items[k].sym then
    k = k + 1 -- struct's super type
  end
  local fields = items[k] and items[k].list or {}
  -- Each option and the name it gives, if any.
  local options = {}
  for j = k + 1, #items do
    local x = items[j]
    if x.kw then
      local nxt = items[j + 1]
      options[x.kw] = nxt and nxt.sym or true
    end
  end
  local function add(n)
    if type(n) == "string" then
      bound[n] = true
    end
  end
  -- The value bindings: the constructor, predicate, accessors and mutators.
  if not options["#:omit-define-values"] then
    local constructor = options["#:constructor-name"]
    if constructor == nil then
      constructor = is_define_struct and ("make-" .. name) or name
    end
    add(constructor)
    add(options["#:extra-constructor-name"])
    add(name .. "?")
    add("struct:" .. name)
    for _, f in ipairs(fields) do
      local field = f.sym or (f.list and f.list[1] and f.list[1].sym)
      if field then
        add(name .. "-" .. field)
        local mutable = options["#:mutable"]
        for _, o in ipairs(f.list or {}) do
          mutable = mutable or o.kw == "#:mutable"
        end
        if mutable then
          add("set-" .. name .. "-" .. field .. "!")
        end
      end
    end
  end
  -- The syntax bindings: the type's name (or #:name's) and #:extra-name's.
  if not options["#:omit-define-syntaxes"] then
    add(options["#:name"] == nil and name or options["#:name"])
    add(options["#:extra-name"])
  end
end

-- Find the names a form binds, from its structure, then walk its
-- subexpressions, but not its binding positions, which are names, not code.
local function add_binders(d, bound)
  if d.quote or not d.list then
    return -- quoted and quasiquoted data, unquotes included, bind nothing
  end
  local items = d.list
  local head = items[1] and items[1].sym
  if QUOTE_FORMS[head] then
    return
  end
  local exprs = {}
  local function expr(x)
    if x then
      exprs[#exprs + 1] = x
    end
  end
  local function rest(from)
    for k = from, #items do
      expr(items[k])
    end
  end
  -- The expressions of a binding list: each clause's initializer, and the
  -- argument of a keyword such as #:when.
  local function clause_exprs(list)
    local xs = list and list.list or {}
    local k = 1
    while k <= #xs do
      local x = xs[k]
      if x.kw then
        if not NO_ARG_KEYWORDS[x.kw] then
          if not NAMING_KEYWORDS[x.kw] then
            expr(xs[k + 1])
          end
          k = k + 1
        end
      elseif x.list then
        for j = 2, #x.list do
          expr(x.list[j])
        end
      end
      k = k + 1
    end
  end
  -- The default expressions in a formals list, or in a define header,
  -- whose first item is the name or a curried header, not a parameter.
  local function default_exprs(formals, is_header)
    for j, x in ipairs(formals and formals.list or {}) do
      if x.list then
        if is_header and j == 1 then
          default_exprs(x, true) -- a curried header's inner list
        else
          for i = 2, #x.list do
            expr(x.list[i])
          end
        end
      end
    end
  end

  if head == "define-syntax-rule" then
    bind_pattern(items[2] or {}, bound) -- its body is a template, not code
  elseif DEFINE_FORMS[head] then
    bind_header(items[2], bound)
    default_exprs(items[2], true)
    rest(3)
  elseif head == "define-values" then
    bind_formals(items[2], bound)
    rest(3)
  elseif head == "struct" or head == "define-struct" then
    bind_struct(items, bound, head == "define-struct")
    -- Option arguments are expressions, except the names options give.
    local k = 3
    while items[k] and not items[k].kw do
      k = k + 1 -- the super type and the fields
    end
    local naming = false
    for j = k, #items do
      local x = items[j]
      if x.kw then
        naming = NAMING_OPTIONS[x.kw]
      elseif not naming then
        expr(x)
      end
    end
  elseif head == "lambda" or head == "λ" then
    bind_formals(items[2], bound)
    default_exprs(items[2])
    rest(3)
  elseif head == "case-lambda" then
    for k = 2, #items do
      local clause = items[k].list or {}
      bind_formals(clause[1], bound)
      default_exprs(clause[1])
      for j = 2, #clause do
        expr(clause[j])
      end
    end
  elseif head == "let/ec" or head == "let/cc" then
    bind(items[2], bound) -- the continuation's name
    rest(3)
  elseif head == "letrec-syntaxes+values" then
    bind_clauses(items[2], bound)
    bind_clauses(items[3], bound)
    clause_exprs(items[2])
    clause_exprs(items[3])
    rest(4)
  elseif LET_FORMS[head] then
    local k = 2
    if items[2] and items[2].sym then
      bind(items[2], bound) -- named let
      k = 3
    end
    bind_clauses(items[k], bound)
    clause_exprs(items[k])
    rest(k + 1)
  elseif head and (head:match("^for%*?$") or head:match("^for%*?/"))
      and not head:match("/derived$") then
    local k = 2
    while items[k] and items[k].kw do
      expr(items[k + 1]) -- #:length n, #:fill v
      k = k + 2
    end
    if head:match("/fold") or head:match("/lists") then
      -- The accumulators or result names. With a custom #:delay-with,
      -- for/foldr leaves the accumulators unbound in the body.
      local custom_delay = false
      for _, x in ipairs(items[k] and items[k].list or {}) do
        custom_delay = custom_delay or x.kw == "#:delay-with"
      end
      if not custom_delay then
        bind_clauses(items[k], bound)
      else
        local acc = items[k].list
        for j, x in ipairs(acc) do
          if x.kw == "#:delay-as" then
            bind(acc[j + 1], bound)
          end
        end
      end
      clause_exprs(items[k])
      k = k + 1
    end
    bind_clauses(items[k], bound)
    clause_exprs(items[k])
    rest(k + 1)
  else
    rest(1)
  end
  for _, x in ipairs(exprs) do
    add_binders(x, bound)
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
      for _, d in ipairs(read_datums(el.text)) do
        add_uses(d, USED)
        add_binders(d, BOUND)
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
