-- Unit tests for the cite/ref helpers.

local amsthm = require("amsthm")

local function citation(id, mode)
  return pandoc.Citation(id, mode or "NormalCitation")
end

describe("cite_to_ref", function()
  local ids, names = { x = "", y = "" }, { x = "Main Theorem", y = "Lemma" }

  local function latex(...)
    local r = amsthm.cite_to_ref(pandoc.Cite({}, { ... }), ids, names)
    return r and pandoc.write(pandoc.Pandoc({ pandoc.Plain(r) }), "latex")
  end

  it("@x -> Name~\\ref{x}", function()
    assert.are.equal("Main Theorem~\\ref{x}", latex(citation("x", "AuthorInText")))
  end)

  it("[@x] -> (Name~\\ref{x})", function()
    assert.are.equal("(Main Theorem~\\ref{x})", latex(citation("x")))
  end)

  it("[-@x] -> \\ref{x}", function()
    assert.are.equal("\\ref{x}", latex(citation("x", "SuppressAuthor")))
  end)

  it("[@x; -@y] and [-@x; -@y]", function()
    assert.are.equal("(Main Theorem~\\ref{x}; \\ref{y})",
      latex(citation("x"), citation("y", "SuppressAuthor")))
    assert.are.equal("\\ref{x}, \\ref{y}",
      latex(citation("x", "SuppressAuthor"), citation("y", "SuppressAuthor")))
  end)

  it("@x [@y] -> the first in the sentence, the rest in parentheses", function()
    assert.are.equal("Main Theorem~\\ref{x} (Lemma~\\ref{y})",
      latex(citation("x", "AuthorInText"), citation("y")))
  end)

  it("leaves a citation with any other key", function()
    assert.is_nil(latex(citation("knuth")))
    assert.is_nil(latex(citation("x"), citation("knuth")))
  end)
end)

describe("resolve_inline (non-LaTeX)", function()
  local options = { identifiers = { thm1 = "1.2.3" }, names = { thm1 = "Main Theorem" } }

  -- A link to #thm1 reading 1.2.3.
  local function assert_link(r)
    assert.are.equal("Link", r.t)
    assert.are.equal("#thm1", r.target)
    assert.are.equal("1.2.3", pandoc.utils.stringify(r))
  end

  -- "(", a link to #thm1, ")".
  local function assert_paren_link(r)
    assert.are.equal(3, #r)
    assert.are.equal("(", r[1].text)
    assert_link(r[2])
    assert.are.equal(")", r[3].text)
  end

  it("[-@id] cite -> linked number", function()
    local r = amsthm.resolve_inline(
      pandoc.Cite({}, { citation("thm1", "SuppressAuthor") }), options)
    assert.are.equal(1, #r)
    assert_link(r[1])
  end)

  it("\\ref{id} raw tex -> linked number", function()
    assert_link(amsthm.resolve_inline(
      pandoc.RawInline("tex", "\\ref{thm1}"), options))
  end)

  it("\\eqref{id} raw tex -> (linked number)", function()
    assert_paren_link(amsthm.resolve_inline(
      pandoc.RawInline("tex", "\\eqref{thm1}"), options))
  end)

  it("@id cite -> name and linked number", function()
    local r = amsthm.resolve_inline(
      pandoc.Cite({}, { citation("thm1", "AuthorInText") }), options)
    -- Only the number is linked, as hyperref links what \\ref prints.
    assert.are.equal("Main Theorem\u{a0}1.2.3", pandoc.utils.stringify(r))
    assert_link(r[#r])
  end)

  it("ignores unknown ids", function()
    local r = amsthm.resolve_inline(
      pandoc.RawInline("tex", "\\ref{nope}"), options)
    assert.is_nil(r)
  end)
end)
