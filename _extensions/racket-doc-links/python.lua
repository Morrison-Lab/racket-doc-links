--[[
The Python module of racket-doc-links: which names a python code block uses,
binds and imports, and where each one is documented.

A dotted name such as `math.sqrt` resolves through the page's imports:
`import math`, `import numpy as np`, `from functools import reduce` and
`from os import path as p` each make a name stand for a module or one of its
members. A name with no import resolves only when it is a built-in (`len`,
`str.join`), so `math.sqrt` with no `import math` is not linked.

A name the page binds itself is not linked anywhere on the page, since
Quarto runs a page's python chunks in one session. The module takes the
names bound by def and class (and def's parameters), assignment targets
(`x = ...`, `x, y = ...`, `x += ...`, `x: int = ...`), for targets
(comprehensions too), `as` in with and except, lambda parameters, `:=`,
global and nonlocal. It does not bind the names in a match pattern, so a
built-in name a case pattern rebinds still links. Like the Racket module,
this is page-wide.

Comments and strings are not code; the code inside an f-string's braces is
not read either.

The name -> URL table, python-doc-links.json, is built by
tools/build-python-map.py from a Sphinx inventory of the Python
documentation (objects.inv) that the repository keeps under
tools/inventories/.
]]

-- The tokens of a block: { t = "name" | "op" | "str" | "num" | "nl", v = text }.
-- Comments and line continuations are dropped.
local OPS3 = { ["**="] = true, ["//="] = true, [">>="] = true,
  ["<<="] = true, ["..."] = true }
local OPS2 = {}
for _, op in ipairs({ "==", "!=", "<=", ">=", "->", ":=", "+=", "-=", "*=",
    "/=", "%=", "&=", "|=", "^=", "@=", "**", "//", "<<", ">>" }) do
  OPS2[op] = true
end

local function is_name_start(c)
  return c:match("[%a_]") or c:byte() >= 0x80
end

local function is_name_char(c)
  return c:match("[%w_]") or c:byte() >= 0x80
end

local function tokenize(text)
  local tokens = {}
  local i, n = 1, #text
  local function emit(t, v)
    tokens[#tokens + 1] = { t = t, v = v }
  end
  -- Skip the string whose quote starts at i.
  local function skip_string()
    local q = text:sub(i, i)
    local triple = text:sub(i, i + 2) == q:rep(3)
    i = i + (triple and 3 or 1)
    while i <= n do
      local c = text:sub(i, i)
      if c == "\\" then
        i = i + 2
      elseif triple and text:sub(i, i + 2) == q:rep(3) then
        i = i + 3
        return
      elseif c == q and not triple then
        i = i + 1
        return
      elseif c == "\n" and not triple then
        return -- an unterminated string ends at the line's end
      else
        i = i + 1
      end
    end
  end
  while i <= n do
    local c = text:sub(i, i)
    if c == "#" then
      i = (text:find("\n", i, true) or n + 1)
    elseif c == "\\" and text:sub(i + 1, i + 1) == "\n" then
      i = i + 2
    elseif c == "\n" then
      emit("nl", c)
      i = i + 1
    elseif c:match("%s") then
      i = i + 1
    elseif c == '"' or c == "'" then
      skip_string()
      emit("str", "")
    elseif is_name_start(c) then
      local j = i
      while j <= n and is_name_char(text:sub(j, j)) do
        j = j + 1
      end
      local word = text:sub(i, j - 1)
      local after = text:sub(j, j)
      if (after == '"' or after == "'") and #word <= 2
          and word:lower():match("^[rbuf]+$") then
        i = j
        skip_string()
        emit("str", "")
      else
        emit("name", word)
        i = j
      end
    elseif c:match("%d") or (c == "." and text:sub(i + 1, i + 1):match("%d")) then
      local j = i
      while j <= n and text:sub(j, j):match("[%w_.]") do
        j = j + 1
      end
      emit("num", text:sub(i, j - 1))
      i = j
    else
      local three, two = text:sub(i, i + 2), text:sub(i, i + 1)
      if OPS3[three] then
        emit("op", three)
        i = i + 3
      elseif OPS2[two] then
        emit("op", two)
        i = i + 2
      else
        emit("op", c)
        i = i + 1
      end
    end
  end
  return tokens
end

local OPENERS = { ["("] = true, ["["] = true, ["{"] = true }
local CLOSERS = { [")"] = true, ["]"] = true, ["}"] = true }

local COMPOUND = { ["if"] = true, ["elif"] = true, ["else"] = true,
  ["while"] = true, ["for"] = true, ["try"] = true, ["except"] = true,
  ["finally"] = true, ["with"] = true, ["def"] = true, ["class"] = true,
  ["async"] = true }

local AUGMENTED = {}
for _, op in ipairs({ "+=", "-=", "*=", "/=", "//=", "%=", "**=", ">>=",
    "<<=", "&=", "|=", "^=", "@=" }) do
  AUGMENTED[op] = true
end

-- Split the tokens into simple statements: at a newline or `;` outside
-- brackets, and after the header colon of a compound statement, so that
-- `if x: y = 1` is two statements.
local function statements(tokens)
  local result, current = {}, {}
  local depth = 0
  local function finish()
    if #current > 0 then
      result[#result + 1] = current
      current = {}
    end
  end
  for _, tok in ipairs(tokens) do
    if tok.t == "op" and OPENERS[tok.v] then
      depth = depth + 1
    elseif tok.t == "op" and CLOSERS[tok.v] then
      depth = math.max(depth - 1, 0)
    end
    if depth == 0 and (tok.t == "nl" or (tok.t == "op" and tok.v == ";")) then
      finish()
    elseif tok.t ~= "nl" then
      current[#current + 1] = tok
      if depth == 0 and tok.t == "op" and tok.v == ":"
          and current[1].t == "name" and COMPOUND[current[1].v] then
        finish()
      end
    end
  end
  finish()
  return result
end

local function is_op(tok, v)
  return tok ~= nil and tok.t == "op" and tok.v == v
end

-- The index of the bracket that closes the one at k.
local function matching(toks, k)
  local depth = 0
  for j = k, #toks do
    if toks[j].t == "op" and OPENERS[toks[j].v] then
      depth = depth + 1
    elseif toks[j].t == "op" and CLOSERS[toks[j].v] then
      depth = depth - 1
      if depth == 0 then
        return j
      end
    end
  end
  return #toks
end

-- Bind the names of an assignment or for target in toks[from..to]: names,
-- tuples and lists of them, and starred names, but not attributes (a.b),
-- subscripts (a[i]) or calls.
local function bind_target(toks, from, to, bound)
  local k = from
  while k <= to do
    local tok = toks[k]
    if tok.t == "name" then
      local nxt = toks[k + 1]
      local prev = toks[k - 1]
      local attribute = is_op(prev, ".") and k > from
      if not attribute and not (k < to and (is_op(nxt, ".") or is_op(nxt, "(")
          or is_op(nxt, "["))) then
        bound[tok.v] = true
      end
      k = k + 1
    elseif tok.t == "op" and OPENERS[tok.v] then
      local prev = toks[k - 1]
      local follows_value = k > from and prev ~= nil
        and (prev.t == "name" or prev.t == "str" or is_op(prev, ")")
          or is_op(prev, "]"))
      if follows_value and tok.v ~= "{" then
        k = matching(toks, k) + 1 -- a subscript or a call: not a target
      else
        k = k + 1 -- a tuple or list of targets
      end
    else
      k = k + 1
    end
  end
end

-- Bind the parameters of a def's parameter list toks[from..to] (the
-- brackets excluded) or of a lambda: each name that starts a parameter.
-- Defaults and annotations are expressions.
local function bind_params(toks, from, to, bound)
  local at_start = true
  local depth = 0
  for k = from, to do
    local tok = toks[k]
    if tok.t == "op" and OPENERS[tok.v] then
      depth = depth + 1
      at_start = false
    elseif tok.t == "op" and CLOSERS[tok.v] then
      depth = depth - 1
    elseif depth == 0 and is_op(tok, ",") then
      at_start = true
    elseif depth == 0 and (is_op(tok, "*") or is_op(tok, "**")) then
      -- *args, **kwargs: at_start keeps its value, since the name follows
    elseif at_start and tok.t == "name" and depth == 0 then
      bound[tok.v] = true
      at_start = false
    else
      at_start = false
    end
  end
end

local function dotted_at(toks, k)
  local parts = { toks[k].v }
  local j = k + 1
  while is_op(toks[j], ".") and toks[j + 1] and toks[j + 1].t == "name" do
    parts[#parts + 1] = toks[j + 1].v
    j = j + 2
  end
  return table.concat(parts, "."), j
end

-- `import a.b as c, d` and `from m import x as y, (z)`.
local function read_import(toks, page)
  if toks[1].v == "import" then
    local k = 2
    while toks[k] and toks[k].t == "name" do
      local path, j = dotted_at(toks, k)
      if toks[j] and toks[j].t == "name" and toks[j].v == "as"
          and toks[j + 1] and toks[j + 1].t == "name" then
        page.imports[toks[j + 1].v] = path
        j = j + 2
      else
        local head = path:match("^[^.]+")
        page.imports[head] = head
      end
      page.modules[path] = true
      k = j
      if is_op(toks[k], ",") then
        k = k + 1
      end
    end
    return
  end
  -- from
  local k = 2
  local relative = false
  while is_op(toks[k], ".") or is_op(toks[k], "...") do
    relative = true
    k = k + 1
  end
  local module = nil
  if toks[k] and toks[k].t == "name" and toks[k].v ~= "import" then
    module, k = dotted_at(toks, k)
  end
  if not (toks[k] and toks[k].v == "import") then
    return
  end
  if module and not relative then
    page.modules[module] = true
  end
  for j = k + 1, #toks do
    local tok = toks[j]
    local prev = toks[j - 1]
    if tok.t == "name" and tok.v ~= "as" then
      local alias_of = nil
      if prev.t == "name" and prev.v == "as" then
        alias_of = toks[j - 2]
      end
      local nxt = toks[j + 1]
      local renamed = nxt and nxt.t == "name" and nxt.v == "as"
      if alias_of or not renamed then
        local member = (alias_of or tok).v
        if relative or not module then
          page.bound[tok.v] = true
        else
          page.imports[tok.v] = module .. "." .. member
        end
      end
    end
  end
end

-- Find the names a statement binds anywhere in it: lambdas, comprehensions
-- and walruses can sit inside any expression.
local function read_binders(toks, page)
  local bound = page.bound
  local first = toks[1]
  if first.t == "name" and (first.v == "global" or first.v == "nonlocal") then
    for k = 2, #toks do
      if toks[k].t == "name" then
        bound[toks[k].v] = true
      end
    end
    return
  end
  local k = 1
  while k <= #toks do
    local tok = toks[k]
    if tok.t == "name" and (tok.v == "def" or tok.v == "class")
        and toks[k + 1] and toks[k + 1].t == "name" then
      bound[toks[k + 1].v] = true
      if tok.v == "def" and is_op(toks[k + 2], "(") then
        local close = matching(toks, k + 2)
        bind_params(toks, k + 3, close - 1, bound)
      end
      k = k + 2
    elseif tok.t == "name" and tok.v == "lambda" then
      local depth, j = 0, k + 1
      while toks[j] and not (depth == 0 and is_op(toks[j], ":")) do
        if toks[j].t == "op" and OPENERS[toks[j].v] then
          depth = depth + 1
        elseif toks[j].t == "op" and CLOSERS[toks[j].v] then
          depth = depth - 1
        end
        j = j + 1
      end
      bind_params(toks, k + 1, j - 1, bound)
      k = k + 1
    elseif tok.t == "name" and tok.v == "for" then
      local depth, j = 0, k + 1
      while toks[j] and not (depth == 0 and toks[j].t == "name"
          and toks[j].v == "in") do
        if toks[j].t == "op" and OPENERS[toks[j].v] then
          depth = depth + 1
        elseif toks[j].t == "op" and CLOSERS[toks[j].v] then
          depth = depth - 1
        end
        j = j + 1
      end
      bind_target(toks, k + 1, j - 1, bound)
      k = k + 1
    elseif tok.t == "name" and tok.v == "as" and toks[k + 1] then
      if toks[k + 1].t == "name" then
        bound[toks[k + 1].v] = true
      elseif is_op(toks[k + 1], "(") then
        bind_target(toks, k + 1, matching(toks, k + 1), bound)
      end
      k = k + 1
    elseif is_op(tok, ":=") and toks[k - 1] and toks[k - 1].t == "name" then
      bound[toks[k - 1].v] = true
      k = k + 1
    else
      k = k + 1
    end
  end
  -- Assignment targets: what comes before each `=` (or augmented `+=`)
  -- outside brackets, and an annotated name (`x: int`).
  local depth, from = 0, 1
  for j, t in ipairs(toks) do
    if t.t == "op" and OPENERS[t.v] then
      depth = depth + 1
    elseif t.t == "op" and CLOSERS[t.v] then
      depth = depth - 1
    elseif depth == 0 and t.t == "op" and (t.v == "=" or AUGMENTED[t.v]) then
      bind_target(toks, from, j - 1, bound)
      from = j + 1
    end
  end
  if first.t == "name" and is_op(toks[2], ":") and not COMPOUND[first.v]
      and first.v ~= "lambda" then
    bound[first.v] = true
  end
end

-- The dotted names a statement uses: a name not after a dot, with the names
-- that follow it through dots. A keyword argument's name (`key=`) is not a use.
local function read_uses(toks, page)
  local k = 1
  while k <= #toks do
    local tok = toks[k]
    if tok.t == "name" and not is_op(toks[k - 1], ".") then
      local path, j = dotted_at(toks, k)
      if not is_op(toks[j], "=") then
        page.used[path] = true
      end
      k = j
    else
      k = k + 1
    end
  end
end

local M = {
  name = "python",
  label = "Python",
  map_file = "python-doc-links.json",
}

local IS_MODULE = {}

function M.load(decode)
  local data = decode(M.map_file)
  M.base = data.base
  M.names = data.names
  for _, name in ipairs(data.modules) do
    IS_MODULE[name] = true
  end
end

function M.page()
  return { used = {}, bound = {}, imports = {}, modules = {} }
end

function M.read_block(page, text)
  for _, toks in ipairs(statements(tokenize(text))) do
    local first = toks[1]
    if first.t == "name" and (first.v == "import" or (first.v == "from"
        and toks[2] and not is_op(toks[2], "("))) then
      read_import(toks, page)
    else
      read_binders(toks, page)
      read_uses(toks, page)
    end
  end
end

local function url_of(full)
  local uri = M.names[full]
  if type(uri) ~= "string" then
    return nil
  end
  if uri:sub(-1) == "$" then
    uri = uri:sub(1, -2) .. full -- Sphinx's shorthand for the name itself
  end
  return M.base .. uri
end

-- The documented name a dotted name stands for on this page, or nil.
-- `inline` lets inline code name a module or member in full (`math.sqrt`)
-- with no import, since inline code has none.
local function resolve(page, path, inline)
  local head, rest = path:match("^([^.]+)(.*)$")
  -- A name the page binds does not link, even when an import also names
  -- it (`import math` then `math = 3`), so the binding is checked first.
  if page.bound[head] then
    return nil
  end
  if page.imports[head] then
    return page.imports[head] .. rest
  end
  if inline or (M.names[head] and not IS_MODULE[head]) then
    return path -- a built-in, such as len or str.join
  end
  return nil
end

-- The links of the page's code blocks: each prefix of a used dotted name
-- that resolves (`math`, `math.sqrt`), and each module an import names.
function M.block_links(page)
  local links = {}
  local function add(path, inline)
    local full = resolve(page, path, inline)
    links[path] = full and url_of(full) or links[path]
  end
  for path in pairs(page.used) do
    local prefix = nil
    for part in path:gmatch("[^.]+") do
      prefix = prefix and (prefix .. "." .. part) or part
      add(prefix)
    end
  end
  for path in pairs(page.modules) do
    local prefix = nil
    for part in path:gmatch("[^.]+") do
      prefix = prefix and (prefix .. "." .. part) or part
      if IS_MODULE[prefix] and not page.bound[part] then
        links[prefix] = links[prefix] or url_of(prefix)
      end
    end
  end
  return links
end

-- The name an inline code links, and its URL, or nil: a dotted name, alone
-- or called (`len(xs)`).
function M.inline_link(page, text)
  local path = text:match("^([%a_][%w_]*[%w_.]*)%s*$")
    or text:match("^([%a_][%w_]*[%w_.]*)%(.*%)$")
  if not path or path:find("%.%.") or path:sub(-1) == "." then
    return nil
  end
  local full = resolve(page, path, true)
  local url = full and url_of(full)
  if url then
    return path, url
  end
end

return M
