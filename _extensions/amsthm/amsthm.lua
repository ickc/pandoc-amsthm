--[[
amsthm.lua — a Pandoc Lua filter implementing the LaTeX amsthm
theorem / proof environments for any output format.

Usage: pandoc -L amsthm.lua input.md -N -o output.<ext>
   or, in Quarto, `filters: [amsthm]` after `quarto add ickc/pandoc-amsthm`

Documentation: https://ickc.github.io/pandoc-amsthm
License: BSD-3-Clause
]]

local M = {}

---------------------------------------------------------------------
-- Constants and module locals
---------------------------------------------------------------------

local stringify = pandoc.utils.stringify

-- LaTeX sectioning units, by depth. Also the valid values of parent_counter.
local PARENT_COUNTERS = {
  part = 0, chapter = 1, section = 2, subsection = 3,
  subsubsection = 4, paragraph = 5, subparagraph = 6,
}
-- Document classes for which pandoc's LaTeX writer makes level-1 headings
-- chapters when --top-level-division is not given.
local CHAPTER_CLASSES = {
  memoir = true, book = true, report = true, scrreprt = true,
  scrreport = true, scrbook = true, extreport = true, extbook = true,
  ["tufte-book"] = true,
}
local STYLES = { "plain", "definition", "remark" }
-- amsthm's built-in styles, in the terms of \newtheoremstyle: the fonts of
-- the heading and the body (lists of FONT_TYPES keys), the punctuation
-- after the heading, and the space after that (" " or "newline").
local BUILTIN_STYLES = {
  plain = { headfont = { "bold" }, bodyfont = { "italic" },
    headpunct = ".", headspace = " " },
  definition = { headfont = { "bold" }, bodyfont = {},
    headpunct = ".", headspace = " " },
  remark = { headfont = { "italic" }, bodyfont = {},
    headpunct = ".", headspace = " " },
}
local FONT_TYPES = { bold = "Strong", italic = "Emph", smallcaps = "SmallCaps" }
local FONT_LATEX = { bold = "\\bfseries", italic = "\\itshape", smallcaps = "\\scshape" }
-- Keys of the amsthm metadata that are options, not styles.
local OPTION_KEYS = {
  styles = true, name_to_text = true, parent_counter = true,
  counter_depth = true, counter_ignore_headings = true, css = true,
  swapnumbers = true, qed_symbol = true,
}
local METADATA_KEY = "amsthm"
local LATEX_LIKE = { latex = true, beamer = true }
local COUNTER_DEPTH_DEFAULT = 0
local QUARTO_PROOF_CLASSES = { proof = true, remark = true, solution = true }

local function is_latex_like(format)
  return LATEX_LIKE[format or FORMAT] == true
end
M.is_latex_like = is_latex_like

-- Formats whose header-includes are HTML, so the filter can ship its CSS.
local HTML_LIKE = {
  html = true, html4 = true, html5 = true, chunkedhtml = true,
  epub = true, epub2 = true, epub3 = true, revealjs = true, slidy = true,
  slideous = true, dzslides = true, s5 = true,
}
-- :where() keeps the specificity at zero, so a rule of the user's own wins
-- wherever their stylesheet sits relative to this one.
local CSS = [[
<style>
:where(.amsthm-qed) { float: right; }
</style>]]

-- Append a block to header-includes, whatever form the user gave it in.
local function add_header_include(meta, block, at_start)
  local hi = meta["header-includes"]
  if hi == nil then
    hi = pandoc.MetaList({})
  elseif pandoc.utils.type(hi) ~= "List" then
    hi = pandoc.MetaList({ hi })
  end
  hi:insert(at_start and 1 or #hi + 1, pandoc.MetaBlocks({ block }))
  meta["header-includes"] = hi
end

---------------------------------------------------------------------
-- Emph / Strong helpers
---------------------------------------------------------------------

-- Recognise the inline element constructors we wrap with.
local INLINE_TYPES = {
  Emph = pandoc.Emph, Underline = pandoc.Underline, Strong = pandoc.Strong,
  Strikeout = pandoc.Strikeout, Superscript = pandoc.Superscript,
  Subscript = pandoc.Subscript, SmallCaps = pandoc.SmallCaps,
  Quoted = pandoc.Quoted, Cite = pandoc.Cite, Link = pandoc.Link,
  Image = pandoc.Image, Span = pandoc.Span,
}

-- Convert every Str into ElementType(Str). Used as a walk callback.
local function to_type(elem_type)
  elem_type = elem_type or "Emph"
  local ctor = INLINE_TYPES[elem_type]
  return function(el)
    if el.t == "Str" then return ctor({ el }) end
    return nil
  end
end
M.to_type = to_type
M.to_emph = to_type("Emph")

-- Spaces look the same in any style, so they are never wrapped on their own.
local BLANK = { Space = true, SoftBreak = true, LineBreak = true }

-- Cancel a double-wrap of the same type (LaTeX: \emph{\emph{x}} == x).
local function cancel_repeated_type(elem_type)
  elem_type = elem_type or "Emph"
  local ctor = INLINE_TYPES[elem_type]
  return function(el)
    if el.t == elem_type then
      local res = {}
      for _, child in ipairs(el.content) do
        if child.t == elem_type then
          for _, c in ipairs(child.content) do res[#res + 1] = c end
        elseif BLANK[child.t] then
          res[#res + 1] = child
        else
          res[#res + 1] = ctor({ child })
        end
      end
      return res
    end
    return nil
  end
end
M.cancel_repeated_type = cancel_repeated_type
M.cancel_emph = cancel_repeated_type("Emph")

-- Flatten a double-wrap of the same type that does not toggle
-- (LaTeX: \textbf{\textbf{x}} == \textbf{x}).
local function flatten_repeated(el)
  local out = pandoc.Inlines({})
  for _, child in ipairs(el.content) do
    if child.t == el.t then out:extend(child.content) else out:insert(child) end
  end
  el.content = out
  return el
end

-- Merge consecutive same-type wraps, with an optional Space between, in
-- the inline content of a block. One pass, so linear in the content length.
local function merge_consecutive_type(elem_type)
  elem_type = elem_type or "Emph"
  local ctor = INLINE_TYPES[elem_type]
  return function(el)
    local content = el.content
    if content == nil or #content < 2 then return nil end
    local out = {}
    -- `run` collects the children of the wrapper being built; it is flushed
    -- into `out` when something other than a mergeable wrapper follows.
    local run
    local mutated = false
    local function flush()
      if run then
        out[#out + 1] = ctor(run)
        run = nil
      end
    end
    local n = #content
    for i = 1, n do
      local cur = content[i]
      if cur.t == elem_type then
        if run then
          mutated = true
        else
          run = {}
        end
        for _, c in ipairs(cur.content) do run[#run + 1] = c end
      elseif run and cur.t == "Space" and i < n and content[i + 1].t == elem_type then
        run[#run + 1] = pandoc.Space()
      else
        flush()
        out[#out + 1] = cur
      end
    end
    flush()
    if mutated then
      el.content = out
      return el
    end
    return nil
  end
end
M.merge_consecutive_type = merge_consecutive_type
M.merge_emph = merge_consecutive_type("Emph")

---------------------------------------------------------------------
-- Cite / ref helpers
---------------------------------------------------------------------

local function cite_to_id_mode(elem)
  if #elem.citations ~= 1 then return nil end
  local c = elem.citations[1]
  return c.id, c.mode
end
M.cite_to_id_mode = cite_to_id_mode

-- Whether a citation has a prefix or suffix, as `[see @a]` and
-- `[@a, p. 3]` do, which a reference to an environment would drop.
local function has_affix(c)
  return #c.prefix > 0 or #c.suffix > 0
end

-- The ids of [@a; @b], a reference to several environments, when each
-- of them is a key of `ids` and none has a prefix or suffix, which the
-- list would drop; nil otherwise, leaving it to citeproc.
local function multi_ref_ids(elem, ids)
  if elem.t ~= "Cite" or #elem.citations < 2 then return nil end
  local out = {}
  for _, c in ipairs(elem.citations) do
    if c.mode ~= "NormalCitation" or not ids[c.id] or has_affix(c) then
      return nil
    end
    out[#out + 1] = c.id
  end
  return out
end
M.multi_ref_ids = multi_ref_ids

-- One reference per id, separated by commas, as one would write
-- \eqref{a}, \eqref{b} by hand.
local function ref_list(ids, one)
  local out = pandoc.Inlines({})
  for i, id in ipairs(ids) do
    if i > 1 then
      out:insert(pandoc.Str(","))
      out:insert(pandoc.Space())
    end
    out:extend(pandoc.Inlines(one(id)))
  end
  return out
end

-- The environment a cited id refers to, among the keys of `ids`, and
-- whether to name it: `@Euler` is `@euler` with the name of its
-- environment before the number, as \Cref would write it. An id that is
-- itself a key always wins.
local function ref_target(id, ids)
  if ids[id] then return id, false end
  local lower = id:gsub("^%u", string.lower)
  if lower ~= id and ids[lower] then return lower, true end
  return nil
end
M.ref_target = ref_target

-- `name`, a no-break space, then `number`: "Theorem 1".
local function named(name, number)
  local out = pandoc.Inlines(name)
  out:insert(pandoc.Str("\u{a0}"))
  out:insert(number)
  return out
end

-- Convert pf.Cite to a raw LaTeX \ref{} / \eqref{}.
-- @param check_id  optional table; transform only if the cite id is a key.
-- @param names     optional table from id to environment name, so that
--                  `@Id` becomes `Name~\ref{id}` and `[@Id]` `(Name~\ref{id})`.
local function cite_to_ref(elem, check_id, names)
  if elem.t ~= "Cite" then return nil end
  local multi = check_id and multi_ref_ids(elem, check_id)
  if multi then
    return ref_list(multi, function(id)
      return pandoc.RawInline("latex", "\\eqref{" .. id .. "}")
    end)
  end
  local id, mode = cite_to_id_mode(elem)
  -- With a prefix or suffix, it is left to citeproc, as [@a; @b] is.
  if id == nil or has_affix(elem.citations[1]) then return nil end
  if mode ~= "NormalCitation" and mode ~= "AuthorInText" then return nil end
  local paren = mode == "NormalCitation"
  local name
  if check_id ~= nil then
    local is_named
    id, is_named = ref_target(id, check_id)
    if id == nil then return nil end
    name = is_named and names and names[id]
  end
  if not name then
    return pandoc.RawInline("latex", (paren and "\\eqref{" or "\\ref{") .. id .. "}")
  end
  local out = named(name, pandoc.RawInline("latex", "\\ref{" .. id .. "}"))
  if paren then
    out:insert(1, pandoc.Str("("))
    out:insert(pandoc.Str(")"))
  end
  return out
end
M.cite_to_ref = cite_to_ref

-- In LaTeX, the font of the text around a reference, such as the italic
-- body of a plain theorem or the heading of a proof, applies to what \ref
-- and an in-text citation print. \eqref is \textup, which undoes a shape
-- (italic, small caps) but not a series (bold). Wrap the references the
-- font applies to before they are resolved, so other output matches.
local function font_ref(elem_type)
  local shape = elem_type ~= "Strong"
  return function(el)
    if el.t == "Cite" then
      local _, mode = cite_to_id_mode(el)
      -- [@a; @b] is written as \eqref{a}, \eqref{b}.
      if #el.citations > 1 then mode = "NormalCitation" end
      if mode ~= "AuthorInText" and (shape or mode ~= "NormalCitation") then
        return nil
      end
    elseif el.format ~= "tex" or not (el.text:match("^\\ref%{.-%}$")
        or (not shape and el.text:match("^\\eqref%{.-%}$"))) then
      return nil
    end
    return INLINE_TYPES[elem_type]({ el })
  end
end
local italic_ref = font_ref("Emph")

---------------------------------------------------------------------
-- The note
---------------------------------------------------------------------

local PORTING_GUIDE = "https://ickc.github.io/pandoc-amsthm/porting.html"

local function is_note_span(el)
  return el ~= nil and el.t == "Span" and el.classes:includes("info")
end

-- Whether an info attribute reads the same as plain text as it did as
-- markdown in v3: letters, digits, spaces and , . ; : ! ? ( ) / -. Not
-- an apostrophe, which markdown made a typographic one.
local function is_plain_text(text)
  return text:find("[^%w%s\128-\255,.;:!?()/%-]") == nil
end
M.is_plain_text = is_plain_text

-- Whether a note has nothing to show: no inlines, or only spaces and
-- line breaks, as `[ ]{.info}` is read.
local function is_blank(inlines)
  for _, e in ipairs(inlines) do
    if e.t ~= "Space" and e.t ~= "SoftBreak" and e.t ~= "LineBreak" then
      return false
    end
  end
  return true
end

-- Take a div's note out of it, and return it as inlines, or nil. The
-- note is a span with class info that starts the div's first block, a
-- paragraph, as pandoc has read it with the document: the span goes,
-- with the space after it, and so does the paragraph if nothing is left
-- in it. The span's other attributes are ignored. Without the span, or
-- with a blank one, the note is the div's info attribute, as plain text,
-- the spaces at its ends dropped.
local function take_note(div, options)
  local note
  local content = div.content
  local first = content[1]
  if first and (first.t == "Para" or first.t == "Plain")
      and is_note_span(first.content[1]) then
    local inlines = first.content
    note = inlines:remove(1).content
    if is_blank(note) then note = nil end
    if inlines[1] and (inlines[1].t == "Space" or inlines[1].t == "SoftBreak") then
      inlines:remove(1)
    end
    if #inlines == 0 then
      content:remove(1)
    else
      first.content = inlines
      content[1] = first
    end
    div.content = content
  end
  local info = div.attributes.info
  -- (up to its last character that is no space: one pass, where a lazy
  -- match before `%s*$` would look again at every run of spaces inside)
  if info then info = info:match("^%s*(.*%S)") or "" end
  if info and info ~= "" then
    if note then
      io.stderr:write("[amsthm] warning: a note in both a leading " ..
        "[...]{.info} span and info=\"" .. info .. "\"; using the span\n")
    else
      if not is_plain_text(info) and not options.warned_info then
        options.warned_info = true
        io.stderr:write("[amsthm] warning: the info attribute is plain text since amsthm " ..
          "v4, so info=\"" .. info .. "\" is shown as typed; " ..
          "write the note as a leading [...]{.info} span to keep its " ..
          "markup (once per document; see " .. PORTING_GUIDE .. ")\n")
      end
      note = pandoc.Inlines(info)
    end
  end
  if note and #note > 0 then return note end
  return nil
end
M.take_note = take_note

---------------------------------------------------------------------
-- NewTheorem / Proof
---------------------------------------------------------------------

local NewTheorem = {}
NewTheorem.__index = NewTheorem

function NewTheorem.new(args)
  local self = setmetatable({}, NewTheorem)
  self.style = args.style
  self.env_name = args.env_name
  self.text = args.text or ""
  self.parent_counter = args.parent_counter
  self.shared_counter = args.shared_counter
  self.numbered = (args.numbered ~= false)
  -- post-init normalisation
  if self.env_name:sub(-1) == "*" then
    self.env_name = self.env_name:sub(1, -2)
    self.numbered = false
  end
  if self.text == nil or self.text == "" then self.text = self.env_name end
  if self.parent_counter ~= nil and not PARENT_COUNTERS[self.parent_counter] then
    io.stderr:write("[amsthm] warning: unsupported parent_counter " ..
      tostring(self.parent_counter) .. ", ignoring\n")
    self.parent_counter = nil
  end
  if self.numbered and self.parent_counter ~= nil and self.shared_counter ~= nil then
    self.shared_counter = nil
  end
  return self
end

function NewTheorem:latex()
  local parts = { "\\newtheorem" }
  if not self.numbered then
    parts[#parts + 1] = "*{" .. self.env_name .. "}{" .. self.text .. "}"
  elseif self.shared_counter == nil then
    if self.parent_counter == nil then
      parts[#parts + 1] = "{" .. self.env_name .. "}{" .. self.text .. "}"
    else
      parts[#parts + 1] = "{" .. self.env_name .. "}{" .. self.text .. "}[" ..
        self.parent_counter .. "]"
    end
  else
    parts[#parts + 1] = "{" .. self.env_name .. "}[" .. self.shared_counter ..
      "]{" .. self.text .. "}"
  end
  return table.concat(parts)
end

function NewTheorem:class_name()
  return (self.env_name:gsub(" ", "_"))
end

function NewTheorem:counter_name()
  return self.shared_counter or self.env_name
end

-- Wrap inlines in the elements of a font, such as { "bold", "italic" }.
local function in_font(inlines, font)
  local out = inlines
  for i = #font, 1, -1 do out = { INLINE_TYPES[FONT_TYPES[font[i]]](out) } end
  return out
end

-- A font in upright shape, as amsthm's \@upn (\textup) sets the number in
-- a heading: without italics or small caps, keeping bold.
local function upright(font)
  local out = {}
  for _, f in ipairs(font) do
    if f == "bold" then out[#out + 1] = f end
  end
  return out
end

-- Join runs of inlines, each { inlines, font }, wrapping each stretch of
-- one font once, so that "Theorem 1." is one Strong rather than three.
local function join_runs(runs)
  local out, content, key, font = {}, nil, nil, nil
  local function flush()
    if content then
      for _, e in ipairs(in_font(content, font)) do out[#out + 1] = e end
    end
  end
  for _, run in ipairs(runs) do
    local k = table.concat(run[2], ",")
    if k ~= key then
      flush()
      content, key, font = {}, k, run[2]
    end
    for _, e in ipairs(run[1]) do content[#content + 1] = e end
  end
  flush()
  return out
end

-- The heading of the environment, as amsthm's \thmhead writes it: the
-- name and the number in the style's heading font, the number upright,
-- the note in parentheses in the note font (medium, upright), and the
-- punctuation, followed by the space after the heading.
function NewTheorem:to_header(options, id, note)
  local style = options.styles[self.style]
  local head = style.headfont

  local theorem_number
  if self.numbered then
    local cname = self:counter_name()
    options.theorem_counters[cname] = (options.theorem_counters[cname] or 0) + 1
    local parts = {}
    local c = options.counters[cname] or { first = 1, depth = 0 }
    for i = c.first, c.depth do
      local n = options.header_counters[i]
      if i == options.part_level then
        -- \thepart is a Roman numeral, and empty before the first part.
        parts[#parts + 1] = n > 0 and pandoc.utils.to_roman_numeral(n) or ""
      else
        parts[#parts + 1] = tostring(n)
      end
    end
    parts[#parts + 1] = tostring(options.theorem_counters[cname])
    theorem_number = table.concat(parts, ".")
    if id and id ~= "" then
      options.identifiers[id] = theorem_number
      options.names[id] = self.text
    end
  end

  local runs = { { pandoc.Inlines(self.text), head } }
  if theorem_number and options.swapnumbers then
    -- \swappedhead: the number first, in the heading font, then a tie.
    table.insert(runs, 1,
      { { pandoc.Str(theorem_number), pandoc.Str("\u{a0}") }, head })
  elseif theorem_number then
    local number = upright(head)
    runs[#runs + 1] = { { pandoc.Space(), pandoc.Str(theorem_number) }, number }
  end
  if note then
    local inlines = pandoc.Inlines({ pandoc.Space(), pandoc.Str("(") })
    inlines:extend(note)
    inlines:insert(pandoc.Str(")"))
    runs[#runs + 1] = { inlines, {} }
  end
  runs[#runs + 1] = { { pandoc.Str(style.headpunct) }, head }

  local out = join_runs(runs)
  out[#out + 1] = style.headspace == "newline" and pandoc.LineBreak() or pandoc.Space()
  return out
end

M.NewTheorem = NewTheorem

local Proof = setmetatable({}, { __index = NewTheorem })
Proof.__index = Proof

-- `text` is the name shown, \proofname in LaTeX.
function Proof.new(text)
  local self = NewTheorem.new({
    style = "proof", env_name = "proof", text = text or "Proof", numbered = false,
  })
  return setmetatable(self, Proof)
end

-- A proof's note is its whole heading, emph-normalised.
function Proof:to_header(_options, _id, note)
  if note == nil then
    return { pandoc.Emph(pandoc.Inlines(self.text .. ".")), pandoc.Space() }
  end
  -- Wrap into a Para so we can walk + apply emph transforms over a block.
  local para = pandoc.Para(note)
  para = para:walk({
    Str = M.to_emph, Emph = M.cancel_emph,
    Cite = italic_ref, RawInline = italic_ref,
  })
  -- merge_consecutive_type operates on the block itself, and `:walk`
  -- visits descendants only, so call it directly.
  M.merge_emph(para)
  local out = {}
  for _, e in ipairs(para.content) do out[#out + 1] = e end
  out[#out + 1] = pandoc.Emph({ pandoc.Str(".") })
  out[#out + 1] = pandoc.Space()
  return out
end

M.Proof = Proof

---------------------------------------------------------------------
-- DocOptions
--
-- The Python version relies on dict insertion order; Lua string-keyed
-- tables have no order, so we maintain BOTH an ordered array of theorem
-- objects (`order`) and a lookup map keyed by class_name (`map`).
---------------------------------------------------------------------

local utype = pandoc.utils.type

-- In pandoc ≥ 3, Meta values are exposed via pandoc.utils.type as
-- "table"   for MetaMap   (plain Lua table with string keys),
-- "List"    for MetaList,
-- "Inlines" for MetaInlines (string-like leaves).
local function is_meta_map(v)  return utype(v) == "table" end
local function is_meta_list(v) return utype(v) == "List" end

-- A metadata value as a list: a single value (`plain: Main Theorem`)
-- becomes a list of one, rather than being iterated token by token.
local function meta_list(node)
  if node == nil then return {} end
  if is_meta_list(node) then return node end
  return { node }
end

-- The name a metadata key stands for. A value is read as markdown, so
-- `Conjecture\*` in a list is `Conjecture*`, but a key is taken as it is
-- written; drop a backslash before punctuation, as markdown does, so the
-- two agree.
local function meta_key(key)
  return (key:gsub("\\(%p)", "%1"))
end
M.meta_key = meta_key

-- The LaTeX unit that level-1 headings map to, as pandoc decides it.
local function top_level_division(meta)
  local tld = PANDOC_WRITER_OPTIONS and PANDOC_WRITER_OPTIONS.top_level_division
  tld = tld and tld:gsub("^top%-level%-", "") or "default"
  if PARENT_COUNTERS[tld] then return tld end
  local class = meta and meta.documentclass and stringify(meta.documentclass)
  return CHAPTER_CLASSES[class] and "chapter" or "section"
end
M.top_level_division = top_level_division

-- How many heading levels step their LaTeX counters. Pandoc's LaTeX
-- writer numbers sections by setting secnumdepth, and a sectioning
-- command deeper than secnumdepth, or any at all without -N, steps no
-- counter.
local function numbered_depth(meta, top)
  local wo = PANDOC_WRITER_OPTIONS
  -- Quarto numbers HTML sections itself, and does not tell a filter
  -- whether it does; take it that it does.
  local quarto_html = quarto ~= nil and not is_latex_like()
  if not (wo and wo.number_sections) and not quarto_html then return 0 end
  -- From the metadata, or a variable (-V), which is a layout Doc.
  local s = meta and meta.secnumdepth and stringify(meta.secnumdepth)
  local var = wo and wo.variables and wo.variables.secnumdepth
  if s == nil and var ~= nil then s = tostring(var) end
  local secnumdepth = s and tonumber(s) or 5
  -- Heading level L is the LaTeX level PARENT_COUNTERS[top] + L - 2.
  return secnumdepth - PARENT_COUNTERS[top] + 2
end

-- A font from the metadata: a name or a list of names, of FONT_TYPES or
-- "normal".
local function read_font(node, where)
  local font = {}
  for _, v in ipairs(meta_list(node)) do
    local name = stringify(v)
    if FONT_TYPES[name] then
      font[#font + 1] = name
    elseif name ~= "normal" then
      io.stderr:write("[amsthm] warning: unknown font " .. name .. " in " ..
        where .. "; use bold, italic, smallcaps or normal\n")
    end
  end
  return font
end

-- The styles: amsthm's built-in ones, and those under `styles`, which
-- take the arguments of \newtheoremstyle. What is left out is as amsthm
-- has it for a theorem: a bold heading, then a period and a space, and
-- the body in the normal font. Returns the styles and the names of the
-- user's, sorted.
local function read_styles(node)
  local styles, names = {}, {}
  for k, v in pairs(BUILTIN_STYLES) do styles[k] = v end
  if not is_meta_map(node) then return styles, names end
  for name in pairs(node) do names[#names + 1] = name end
  table.sort(names)
  local kept = {}
  for _, name in ipairs(names) do
    local spec = node[name]
    if OPTION_KEYS[name] then
      io.stderr:write("[amsthm] warning: a style cannot be called " .. name ..
        ", which is an option of its own; ignoring it\n")
    elseif name == "proof" then
      io.stderr:write("[amsthm] warning: a style cannot be called proof, " ..
        "which lists the proof environments; ignoring it\n")
    elseif not is_meta_map(spec) then
      io.stderr:write("[amsthm] warning: style " .. name ..
        " is not a map of its settings; ignoring it\n")
    else
      local function get(key, default)
        return spec[key] ~= nil and stringify(spec[key]) or default
      end
      local where = "style " .. name
      styles[name] = {
        headfont = spec.headfont ~= nil and read_font(spec.headfont, where)
          or { "bold" },
        bodyfont = read_font(spec.bodyfont, where),
        headpunct = get("headpunct", "."),
        headspace = get("headspace", " "),
        -- LaTeX only: space above and below, and the heading's indent.
        above = get("above", ""), below = get("below", ""),
        indent = get("indent", ""),
      }
      kept[#kept + 1] = name
    end
  end
  return styles, kept
end

local function from_meta(meta)
  local opt_node = meta and meta[METADATA_KEY] or nil
  local opt = {}
  -- An empty `amsthm:` is a string, not a map, and defines nothing.
  if is_meta_map(opt_node) then
    -- MetaMap behaves as a table with string keys.
    for k, v in pairs(opt_node) do opt[k] = v end
  end

  local name_to_text = {}
  if is_meta_map(opt.name_to_text) then
    for k, v in pairs(opt.name_to_text) do name_to_text[meta_key(k)] = stringify(v) end
  elseif opt.name_to_text ~= nil and stringify(opt.name_to_text) ~= "" then
    -- An empty `name_to_text:`, its entries commented out, names nothing;
    -- nor does `name_to_text: ""`.
    io.stderr:write("[amsthm] warning: name_to_text is not a map from " ..
      "names to their text; ignoring it\n")
  end
  -- parent_counter is one unit for every environment, or a map from an
  -- environment's name to its unit, as \newtheorem takes one each.
  local parent_counters = {}
  local parent_counter
  if is_meta_map(opt.parent_counter) then
    for k, v in pairs(opt.parent_counter) do parent_counters[meta_key(k)] = stringify(v) end
  elseif opt.parent_counter ~= nil then
    parent_counter = stringify(opt.parent_counter)
  end
  local function parent_of(name)
    return parent_counters[name] or parent_counter
  end

  local theorems_order = {}
  local theorems_map = {}

  local function add(t)
    theorems_order[#theorems_order + 1] = t
    theorems_map[t:class_name()] = t
  end

  local styles, user_styles = read_styles(opt.styles)
  local style_order = {}
  for _, name in ipairs(STYLES) do style_order[#style_order + 1] = name end
  for _, name in ipairs(user_styles) do
    if not BUILTIN_STYLES[name] then style_order[#style_order + 1] = name end
  end

  for _, style in ipairs(style_order) do
    local entries = meta_list(opt[style])
    for _, entry in ipairs(entries) do
      -- Each entry is either a MetaInlines (string) or a MetaMap (single-key).
      if is_meta_map(entry) then
        -- pandoc hands over a YAML map with its keys sorted, not in the
        -- order written, and pairs() has no order at all; sort, so the
        -- output is reproducible and the same as with the Python filter.
        local keys = {}
        for key in pairs(entry) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
          local value = entry[key]
          local key_s = meta_key(key)
          local owner = NewTheorem.new({
            style = style, env_name = key_s,
            text = name_to_text[key_s] or "",
            parent_counter = parent_of(key_s),
          })
          add(owner)
          -- A name listed under it shares its counter; an unnumbered
          -- environment has none, so then each is numbered on its own.
          local function add_sharer(v)
            local v_s = stringify(v)
            local t = NewTheorem.new({
              style = style, env_name = v_s,
              text = name_to_text[v_s] or "",
              shared_counter = owner.numbered and key_s or nil,
              parent_counter = not owner.numbered and parent_of(v_s) or nil,
            })
            if t.numbered and not owner.numbered then
              io.stderr:write("[amsthm] warning: " .. owner.env_name ..
                " is unnumbered, so it has no counter for " .. t.env_name ..
                " to share; numbering " .. t.env_name .. " on its own\n")
            end
            add(t)
          end
          -- value: MetaList of names OR single name
          if is_meta_list(value) then
            for _, v in ipairs(value) do add_sharer(v) end
          else
            add_sharer(value)
          end
        end
      else
        local key_s = stringify(entry)
        add(NewTheorem.new({
          style = style, env_name = key_s,
          text = name_to_text[key_s] or "",
          parent_counter = parent_of(key_s),
        }))
      end
    end
  end

  -- Proof is predefined. An empty name is no name, as for any other
  -- environment: "Proof", and in LaTeX babel's for the language.
  local proof_name = name_to_text.proof
  if proof_name == "" then proof_name = nil end
  local proof = Proof.new(proof_name)
  theorems_order[#theorems_order + 1] = proof
  theorems_map[proof:class_name()] = proof

  local top = top_level_division(meta)
  -- With parts at level 1: a part steps no other counter, and appears in
  -- a theorem's number only when theorems are numbered within parts.
  local part_level = (top == "part") and 1 or nil
  -- For each counter, the heading levels in its number, first to depth;
  -- a heading at one of them restarts it. counter_depth is the deepest.
  local explicit_depth = opt.counter_depth
    and tonumber(stringify(opt.counter_depth)) or nil
  local counters = {}
  local counter_depth = explicit_depth or COUNTER_DEPTH_DEFAULT
  for _, t in ipairs(theorems_order) do
    if t.numbered and t.shared_counter == nil then
      local c = { first = 1, depth = explicit_depth or COUNTER_DEPTH_DEFAULT }
      local p = t.parent_counter
      if explicit_depth == nil and p then
        -- Number within the heading level that LaTeX would number within.
        c.depth = math.max(0, PARENT_COUNTERS[p] - PARENT_COUNTERS[top] + 1)
        if part_level and p ~= "part" then c.first = 2 end
      end
      counters[t:counter_name()] = c
      counter_depth = math.max(counter_depth, c.depth)
    end
  end
  for name in pairs(parent_counters) do
    local t = theorems_map[(name:gsub(" ", "_"))]
    if t and t.shared_counter then
      io.stderr:write("[amsthm] warning: " .. name .. " shares the counter of " ..
        t.shared_counter .. ", so its parent_counter is " .. t.shared_counter ..
        "'s; ignoring the one given\n")
    end
  end

  local ignore = {}
  if opt.counter_ignore_headings then
    for _, e in ipairs(meta_list(opt.counter_ignore_headings)) do
      ignore[stringify(e)] = true
    end
  end

  -- Start where pandoc starts numbering sections, so --number-offset
  -- moves the theorem numbers along with the section numbers.
  local offset = PANDOC_WRITER_OPTIONS and PANDOC_WRITER_OPTIONS.number_offset or {}
  local header_counters = {}
  for i = 1, counter_depth do header_counters[i] = offset[i] or 0 end

  local css = true
  if opt.css ~= nil then css = (stringify(opt.css) ~= "false") end
  -- The end-of-proof symbol, as TeX math: `$\blacksquare$` in the metadata
  -- is math, and a bare `\blacksquare` raw TeX.
  local qed_symbol = "\\Box"
  local qed_kind = opt.qed_symbol ~= nil and utype(opt.qed_symbol) or nil
  if qed_kind and qed_kind ~= "Inlines" and qed_kind ~= "string" then
    io.stderr:write("[amsthm] warning: qed_symbol is not math or text; " ..
      "ignoring it\n")
  elseif qed_kind then
    local parts = {}
    pandoc.Inlines(opt.qed_symbol):walk({
      Math = function(m) parts[#parts + 1] = m.text end,
      RawInline = function(r) parts[#parts + 1] = r.text end,
      Str = function(t) parts[#parts + 1] = t.text end,
    })
    if #parts > 0 then qed_symbol = table.concat(parts, " ") end
  end
  local swapnumbers = opt.swapnumbers ~= nil and stringify(opt.swapnumbers) == "true"

  return {
    css = css,
    styles = styles,
    user_styles = user_styles,
    swapnumbers = swapnumbers,
    qed_symbol = qed_symbol,
    counters = counters,
    numbered_depth = numbered_depth(meta, top),
    part_level = part_level,
    proof_name = proof_name,
    theorems_order = theorems_order,
    theorems_map = theorems_map,
    counter_depth = counter_depth,
    counter_ignore_headings = ignore,
    header_counters = header_counters,
    theorem_counters = {},
    identifiers = {},
    names = {},
    unnumbered = {},
    warned = {},
  }
end

local function options_to_latex(options)
  local cur_style = ""
  local lines = {}
  if options.qed_symbol ~= "\\Box" then
    lines[#lines + 1] = "\\renewcommand{\\qedsymbol}{\\ensuremath{" ..
      options.qed_symbol .. "}}"
  end
  -- \newtheoremstyle{name}{above}{below}{body font}{indent}{heading font}
  --   {punctuation}{space after the heading}{heading layout}
  for _, name in ipairs(options.user_styles) do
    local st = options.styles[name]
    -- \normalfont for none: an empty argument keeps the font around it,
    -- which for the heading is the body font.
    local function fonts(font)
      if #font == 0 then return "\\normalfont" end
      local out = {}
      for _, f in ipairs(font) do out[#out + 1] = FONT_LATEX[f] end
      return table.concat(out)
    end
    local space = st.headspace == "newline" and "\\newline" or st.headspace
    lines[#lines + 1] = "\\newtheoremstyle{" .. name .. "}{" .. st.above ..
      "}{" .. st.below .. "}{" .. fonts(st.bodyfont) ..
      "}{" .. st.indent .. "}{" .. fonts(st.headfont) .. "}{" .. st.headpunct ..
      "}{" .. space .. "}{}"
  end
  -- Before \newtheorem, which takes the order from it.
  if options.swapnumbers then lines[#lines + 1] = "\\swapnumbers" end
  if options.proof_name then
    -- At the start of the document, after babel sets the name for the
    -- document's language.
    lines[#lines + 1] = "\\AtBeginDocument{\\renewcommand{\\proofname}{" ..
      options.proof_name .. "}}"
  end
  for _, theorem in ipairs(options.theorems_order) do
    if getmetatable(theorem) ~= Proof then
      if theorem.style ~= cur_style then
        cur_style = theorem.style
        lines[#lines + 1] = "\\theoremstyle{" .. cur_style .. "}"
      end
      lines[#lines + 1] = theorem:latex()
    end
  end
  return table.concat(lines, "\n")
end
M.options_to_latex = options_to_latex
M.from_meta = from_meta

---------------------------------------------------------------------
-- Filter passes
---------------------------------------------------------------------

-- The theorem a div is, from its classes. A div that names two different
-- environments is left alone, with a warning when `warn` is set.
local function find_theorem(options, classes, warn)
  local found, names = nil, {}
  for _, cls in ipairs(classes) do
    local theorem = options.theorems_map[cls]
    if theorem and theorem ~= found then
      if found == nil then
        found = theorem
      elseif not names[cls] then
        names[#names + 1] = cls
        names[cls] = true
      end
    end
  end
  if #names > 0 then
    if warn then
      io.stderr:write("[amsthm] warning: multiple environments found: " ..
        found:class_name() .. ", " .. table.concat(names, ", ") .. "; skipping\n")
    end
    return nil
  end
  return found
end

-- Set a theorem's content in its style's body font, such as the plain
-- style's italics. Theorems nested inside are held out of the walk, as
-- each has a style of its own.
local function style_body(div, options, bodyfont)
  local held = {}
  -- Each placeholder's attribute starts with the address of `held`,
  -- which no document can know, so a div of the user's that happens to
  -- have the attribute is not taken for one.
  local mark = tostring(held) .. " "
  local body = pandoc.Div(div.content):walk({
    traverse = "topdown",
    Div = function(d)
      if find_theorem(options, d.classes) then
        held[#held + 1] = d
        return pandoc.Div({}, pandoc.Attr("", {}, { ["amsthm-held"] = mark .. #held })), false
      end
      return nil
    end,
  })
  for _, font in ipairs(bodyfont) do
    local T = FONT_TYPES[font]
    local merge = merge_consecutive_type(T)
    local ref = font_ref(T)
    body = body:walk({
      -- Only \emph toggles: bold in bold, as \textbf in \bfseries, stays bold.
      Str = to_type(T),
      [T] = T == "Emph" and cancel_repeated_type(T) or flatten_repeated,
      Cite = ref, RawInline = ref,
      Para = merge, Plain = merge, Header = merge,
    })
  end
  if #held > 0 then
    body = body:walk({
      Div = function(d)
        local i = d.attributes["amsthm-held"]
        if i and i:sub(1, #mark) == mark then
          return held[tonumber(i:sub(#mark + 1))]
        end
        return nil
      end,
    })
  end
  div.content = body.content
  return div
end

-- amsthm's \mathqed, \quad\qedsymbol, as TeX math.
local function qed_math(options)
  local symbol = options.qed_symbol
  -- A space keeps \quad apart from a symbol that starts with a letter.
  return "\\quad" .. (symbol:match("^%a") and " " or "") .. symbol
end

-- The end-of-proof symbol, as a span that the CSS pushes to the right.
local function qed_span(options)
  return pandoc.Span({ pandoc.Math("InlineMath", qed_math(options)) },
    pandoc.Attr("", { "amsthm-qed" }))
end

-- amsthm's \qedhere, which puts the symbol where it is instead of at the
-- end of the proof. In math it is \mathqed, \quad\qedsymbol, in place; in
-- text it is \qed. Theorems and proofs nested in this one are left to
-- their own. Returns whether there was a \qedhere.
local function place_qedhere(div, options)
  local placed = false
  local symbol = qed_math(options):gsub("%%", "%%%%")
  div.content = pandoc.Blocks(div.content):walk({
    traverse = "topdown",
    Div = function(d)
      if find_theorem(options, d.classes) then return nil, false end
      return nil
    end,
    Math = function(m)
      local text, n = m.text:gsub("\\qedhere%f[^%a]", symbol)
      if n == 0 then return nil end
      placed = true
      m.text = text
      return m
    end,
    Inlines = function(inlines)
      local out, changed = pandoc.Inlines({}), false
      for _, e in ipairs(inlines) do
        if e.t == "RawInline" and (e.format == "tex" or e.format == "latex")
            and e.text:match("^%s*\\qedhere%s*$") then
          -- \qed starts with \unskip.
          while #out > 0 and BLANK[out[#out].t] do out:remove() end
          out:insert(qed_span(options))
          placed, changed = true, true
        else
          out:insert(e)
        end
      end
      if changed then return out end
      return nil
    end,
  })
  return placed
end

-- non-LaTeX transform: prepend the theorem header, do plain-style emph,
-- track counters and identifiers.
local function amsthm_block(div, options)
  local theorem = find_theorem(options, div.classes, true)
  if not theorem then return nil end

  -- Before the body is set in its font, which the note is not.
  local note = take_note(div, options)
  local id = div.identifier
  if not theorem.numbered and id ~= "" then options.unnumbered[id] = true end
  local header = theorem:to_header(options, id, note)
  -- to_header ends with a Space; keep it outside the title span.
  local title = {}
  for i = 1, #header - 1 do title[i] = header[i] end
  header = { pandoc.Span(title, pandoc.Attr("", { "amsthm-title" })), header[#header] }

  local style = options.styles[theorem.style]
  if style and #style.bodyfont > 0 then
    div = style_body(div, options, style.bodyfont)
  end

  -- Prepend header to the first block's inline list when it is a
  -- paragraph, otherwise wrap into a fresh Para: a heading keeps a line
  -- of its own, as \begin{Theorem} is set before it in LaTeX.
  local first = div.content[1]
  if first and (first.t == "Para" or first.t == "Plain") then
    local new_inlines = {}
    for _, e in ipairs(header) do new_inlines[#new_inlines + 1] = e end
    for _, e in ipairs(first.content) do new_inlines[#new_inlines + 1] = e end
    first.content = new_inlines
    div.content[1] = first
  else
    table.insert(div.content, 1, pandoc.Para(header))
  end

  if theorem.style == "proof" and not place_qedhere(div, options) then
    -- amsthm's \qed is \nobreak\hfill\quad\openbox. As math, \quad\Box
    -- renders in every format: \Box is amssymb's \openbox, and TeX does not
    -- break a line inside a formula, which stands in for \nobreak. Only
    -- \hfill is left out, for the CSS to do in HTML.
    local qed = qed_span(options)
    local last = div.content[#div.content]
    if last and (last.t == "Para" or last.t == "Plain") then
      local ic = last.content
      ic[#ic + 1] = qed
      last.content = ic
      div.content[#div.content] = last
    else
      div.content[#div.content + 1] = pandoc.Para({ qed })
    end
  end

  -- Quarto renders divs with these classes as its own proof environments,
  -- which would add a second header on top of this one. Drop them once
  -- handled; the amsthm-<style> class below says what the div is.
  if quarto then
    div.classes = div.classes:filter(function(cls)
      return not QUARTO_PROOF_CLASSES[cls]
    end)
  end
  div.classes:insert("amsthm")
  if not div.classes:includes("amsthm-" .. theorem.style) then
    div.classes:insert("amsthm-" .. theorem.style)
  end

  return div
end

-- Warn, once per id, about a reference to an unnumbered environment. LaTeX
-- prints the number of whatever was numbered last before it, usually the
-- section, which other output cannot follow, so it leaves it unresolved.
local function warn_unnumbered(elem, options)
  local ids = {}
  if elem.t == "Cite" then
    for _, c in ipairs(elem.citations) do ids[#ids + 1] = c.id end
  elseif elem.format == "tex" then
    local kind, id = elem.text:match("^\\(%a+)%{(.-)%}$")
    if kind == "ref" or kind == "eqref" then ids[1] = id end
  end
  for _, id in ipairs(ids) do
    id = ref_target(id, options.unnumbered)
    if id and not options.warned[id] then
      options.warned[id] = true
      io.stderr:write("[amsthm] warning: reference to the unnumbered " ..
        "environment " .. id .. "; LaTeX prints the last number before it, " ..
        "other output leaves it unresolved\n")
    end
  end
  -- [see @a], [@a, p. 3]: one environment, with a prefix or suffix.
  if elem.t == "Cite" and #elem.citations == 1 and has_affix(elem.citations[1]) then
    local id = elem.citations[1].id
    if ref_target(id, options.identifiers) or ref_target(id, options.unnumbered) then
      io.stderr:write("[amsthm] warning: a reference to an environment " ..
        "cannot carry a prefix or suffix, and is left to citeproc: " ..
        pandoc.utils.stringify(elem) .. "\n")
    end
  end
  -- [@a; @knuth]: environments and other keys in one citation.
  if elem.t == "Cite" and #elem.citations > 1 then
    local ours, others, named, affixed = false, false, false, false
    for _, c in ipairs(elem.citations) do
      if #c.prefix > 0 or #c.suffix > 0 then affixed = true end
      if options.identifiers[c.id] or options.unnumbered[c.id] then
        ours = true
      elseif ref_target(c.id, options.identifiers) then
        named = true
      else
        others = true
      end
    end
    if named then
      io.stderr:write("[amsthm] warning: a reference to several " ..
        "environments cannot name them, and is left to citeproc: " ..
        pandoc.utils.stringify(elem) .. "\n")
    elseif ours and others then
      io.stderr:write("[amsthm] warning: a citation mixes environments " ..
        "with other keys, and is left to citeproc: " ..
        pandoc.utils.stringify(elem) .. "\n")
    elseif ours and affixed then
      io.stderr:write("[amsthm] warning: a reference to several " ..
        "environments cannot carry a prefix or suffix, and is left to " ..
        "citeproc: " .. pandoc.utils.stringify(elem) .. "\n")
    end
  end
end
M.warn_unnumbered = warn_unnumbered

-- A reference to the environment `id`, numbered `n`: the number as a link
-- to it, led by the environment's name when `name` is given, and in
-- parentheses when `paren` is set. Only the number is linked, as hyperref
-- links what \ref and \eqref print.
local function ref_link(id, n, paren, name)
  local link = pandoc.Link({ pandoc.Str(n) }, "#" .. id)
  if not name and not paren then return link end
  local out = name and named(name, link) or pandoc.Inlines({ link })
  if paren then
    out:insert(1, pandoc.Str("("))
    out:insert(pandoc.Str(")"))
  end
  return out
end

-- Resolve [@id] / @id citations and \ref{}/\eqref{} raw tex to numbers.
local function resolve_inline(elem, options)
  local multi = multi_ref_ids(elem, options.identifiers)
  if multi then
    return ref_list(multi, function(id)
      return ref_link(id, options.identifiers[id], true)
    end)
  end
  if elem.t == "Cite" then
    local id, mode = cite_to_id_mode(elem)
    -- With a prefix or suffix, it is left to citeproc, as [@a; @b] is.
    if id and has_affix(elem.citations[1]) then return nil end
    local is_named
    if id then id, is_named = ref_target(id, options.identifiers) end
    if id then
      local n = options.identifiers[id]
      local name = is_named and options.names and options.names[id] or nil
      if mode == "NormalCitation" then return ref_link(id, n, true, name) end
      if mode == "AuthorInText" then return ref_link(id, n, false, name) end
    end
  elseif elem.t == "RawInline" and elem.format == "tex" then
    local kind, id = elem.text:match("^\\(%a+)%{(.-)%}$")
    if kind and id and (kind == "ref" or kind == "eqref")
       and options.identifiers[id] then
      return ref_link(id, options.identifiers[id], kind == "eqref")
    end
  end
  return nil
end
M.resolve_inline = resolve_inline

-- LaTeX: collect ids (pass 1) and emit \begin{env}…\end{env} (pass 2).
local function collect_ref_id(div, options)
  local theorem = find_theorem(options, div.classes, true)
  if not theorem then return nil end
  if div.identifier and div.identifier ~= "" then
    options.identifiers[div.identifier] = ""
    options.names[div.identifier] = theorem.text
    if not theorem.numbered then options.unnumbered[div.identifier] = true end
  end
  return nil
end

-- Wrap the div's own blocks in \begin{env}…\end{env}, rather than render
-- them to a string here: the blocks stay in the document, so theorems
-- nested inside, citations, the user's writer options and anything run
-- after this filter (citeproc, Quarto's crossrefs) still get to them.
local function amsthm_latex_block(div, options)
  local theorem = find_theorem(options, div.classes)
  if not theorem then return nil end
  local open = { pandoc.RawInline("latex", "\\begin{" .. theorem.env_name .. "}") }
  local note = take_note(div, options)
  if note then
    -- The writer escapes brackets in text, but not in math, citations,
    -- images (\includegraphics[width=...]) or raw TeX, where a ] would end
    -- the optional argument early.
    local brace = false
    local function unsafe() brace = true end
    local scan = { Math = unsafe, Cite = unsafe, Image = unsafe, RawInline = unsafe }
    for _, e in ipairs(note) do
      if scan[e.t] then brace = true else e:walk(scan) end
    end
    open[#open + 1] = pandoc.RawInline("latex", brace and "[{" or "[")
    for _, e in ipairs(note) do open[#open + 1] = e end
    open[#open + 1] = pandoc.RawInline("latex", brace and "}]" or "]")
  end
  if div.identifier ~= "" then
    open[#open + 1] = pandoc.RawInline("latex", "\\label{" .. div.identifier .. "}")
  end
  local close = pandoc.RawInline("latex", "\\end{" .. theorem.env_name .. "}")

  -- Share a line with the first and last paragraphs where there are some,
  -- as the environment would be written by hand.
  local content = div.content
  local first = content[1]
  if first and (first.t == "Para" or first.t == "Plain") then
    open[#open + 1] = pandoc.RawInline("latex", "\n")
    for _, e in ipairs(first.content) do open[#open + 1] = e end
    first.content = open
    content[1] = first
  else
    content:insert(1, pandoc.Plain(open))
  end
  local last = content[#content]
  if last.t == "Para" or last.t == "Plain" then
    local inlines = {}
    for _, e in ipairs(last.content) do inlines[#inlines + 1] = e end
    inlines[#inlines + 1] = pandoc.RawInline("latex", "\n")
    inlines[#inlines + 1] = close
    last.content = inlines
    content[#content] = last
  else
    content:insert(pandoc.Plain({ close }))
  end
  -- A bare Div, so the LaTeX writer adds no \label of its own and Quarto
  -- does not take it for one of its own proof environments.
  return pandoc.Div(content)
end

---------------------------------------------------------------------
-- Filter entry point
---------------------------------------------------------------------

-- The filter is structured as two passes, mirroring the Python
-- `run_filters((action1, action2))` flow. State lives on the upvalue
-- `options`, populated in pass-1's `Pandoc` walker before any blocks.
local function build_filters()
  local options
  local latex_like = is_latex_like()

  local environments = {
    traverse = "topdown",
    Div = function(d)
      if latex_like then
        return collect_ref_id(d, options)
      else
        return amsthm_block(d, options)
      end
    end,
  }

  local body = {
    traverse = "topdown",
    Div = environments.Div,
    Header = function(h)
      if latex_like then return nil end
      -- \section* and the like do not step LaTeX's counters, and neither
      -- do headings that LaTeX does not number.
      local level = h.level
      if level <= options.counter_depth and level <= options.numbered_depth
          and not h.classes:includes("unnumbered") then
        local s = stringify(h)
        if not options.counter_ignore_headings[s] then
          options.header_counters[level] =
            (options.header_counters[level] or 0) + 1
          if level ~= options.part_level then
            for i = level + 1, options.counter_depth do
              options.header_counters[i] = 0
            end
          end
          -- Restart each counter numbered within this level or above it.
          for name, c in pairs(options.counters) do
            if level >= c.first and level <= c.depth then
              options.theorem_counters[name] = nil
            end
          end
        end
      end
      return nil
    end,
  }

  local pass1 = {
    traverse = "topdown",
    Pandoc = function(doc)
      options = from_meta(doc.meta)
      local unnumbered_sections = false
      for _, c in pairs(options.counters) do
        if c.depth >= c.first and options.numbered_depth < c.first then
          unnumbered_sections = true
        end
      end
      if unnumbered_sections then
        io.stderr:write("[amsthm] warning: theorems are numbered within " ..
          "sections that are not numbered, so their numbers start with 0 " ..
          "as in LaTeX; pass -N (--number-sections)\n")
      end
      if latex_like then
        -- Load amsthm first, so \newtheoremstyle in the user's own
        -- header-includes works; define the environments last, so they can
        -- use those styles.
        add_header_include(doc.meta,
          pandoc.RawBlock("latex", "\\usepackage{amsthm}"), true)
        add_header_include(doc.meta,
          pandoc.RawBlock("latex", options_to_latex(options)))
      elseif HTML_LIKE[FORMAT] and options.css then
        add_header_include(doc.meta, pandoc.RawBlock("html", CSS))
      end
      -- The metadata first, as LaTeX sets an abstract before the body. Its
      -- headings are not sections of the document (pandoc-crossref leaves
      -- the titles of its lists there), so they are not counted.
      doc.meta = pandoc.Pandoc({}, doc.meta):walk(environments).meta
      doc.blocks = doc.blocks:walk(body)
      return doc, false
    end,
  }

  local pass2 = {
    traverse = "topdown",
    Div = function(d)
      if latex_like then return amsthm_latex_block(d, options) end
      return nil
    end,
    Cite = function(c)
      warn_unnumbered(c, options)
      if latex_like then return cite_to_ref(c, options.identifiers, options.names) end
      return resolve_inline(c, options)
    end,
    RawInline = function(r)
      warn_unnumbered(r, options)
      if latex_like then return nil end
      return resolve_inline(r, options)
    end,
  }

  return { pass1, pass2 }
end

M._build_filters = build_filters

-- When loaded as a pandoc Lua filter, return the filter list directly.
-- When `require`d (e.g. from spec/run.lua) return the module table.
if pandoc and FORMAT then
  PANDOC_VERSION:must_be_at_least "3.1.1"
  return build_filters()
else
  return M
end
