-- End-to-end regression tests: run the `pandoc` binary with the filter on
-- the small inputs in tests/cases/ and check the parts of the output that
-- each one is about.

local FILTER = "_extensions/amsthm/amsthm.lua"

-- Run pandoc on a case; return stdout and stderr.
local function run(case, args)
  local err_path = os.tmpname()
  local p = assert(io.popen(
    "pandoc -L " .. FILTER .. " tests/cases/" .. case .. " --wrap=none " ..
    args .. " 2>" .. err_path, "r"))
  local out = p:read("*a")
  p:close()
  local f = assert(io.open(err_path, "r"))
  local err = f:read("*a")
  f:close()
  os.remove(err_path)
  return out, err
end

local function has(s, sub)
  if not s:find(sub, 1, true) then
    error(("expected to find %q in:\n%s"):format(sub, s), 2)
  end
end

local function lacks(s, sub)
  if s:find(sub, 1, true) then
    error(("expected not to find %q in:\n%s"):format(sub, s), 2)
  end
end

local function count(s, sub)
  local n, i = 0, 1
  while true do
    local j = s:find(sub, i, true)
    if not j then return n end
    n, i = n + 1, j + 1
  end
end

local LATEX = "-t latex -s --template tests/template.latex"

describe("nested theorems", function()
  it("keep their own environments in LaTeX", function()
    local out = run("nested.md", LATEX)
    has(out, "\\begin{Theorem}\\label{thm-outer}")
    has(out, "\\begin{Theorem}\\label{thm-inner}")
    has(out, "\\begin{Definition}")
    has(out, "\\begin{Theorem}\\label{thm-in-proof}")
    assert.are.equal(4, count(out, "\\end{Theorem}") + count(out, "\\end{Definition}"))
    -- Each label once: no second one from the LaTeX writer.
    lacks(out, "phantomsection")
    has(out, "See (Theorem~\\ref{thm-inner}) and (Theorem~\\ref{thm-in-proof}).")
  end)

  it("are numbered in document order, as in LaTeX", function()
    local out = run("nested.md", "-t markdown")
    has(out, "[**Theorem 1.**]{.amsthm-title} *Outer statement.*")
    has(out, "[**Theorem 2.**]{.amsthm-title} *Inner statement.*")
    has(out, "[**Theorem 3.**]{.amsthm-title} *A theorem inside a proof.*")
    has(out, "See (Theorem\u{a0}[2](#thm-inner)) and (Theorem\u{a0}[3](#thm-in-proof)).")
  end)

  it("keep their own style inside a plain theorem", function()
    local out = run("nested.md", "-t markdown")
    has(out, "[**Definition 1.**]{.amsthm-title} A definition inside a theorem.")
  end)
end)

describe("a div of the user's with the attribute amsthm-held", function()
  it("is left alone, and not taken for a nested environment", function()
    local out = run("held-attribute.md", "-t markdown")
    has(out, "::: {amsthm-held=\"1\"}\n*A div of the user's own.*\n:::")
    assert.are.equal(1, count(out, "Inner."))
    lacks(out, "Theorem 3")
  end)
end)

describe("a note, a span with class info that starts the first paragraph", function()
  it("is the note in parentheses in other output", function()
    local out = run("note-span.md", "-t markdown")
    has(out, "[**Theorem 1** (Lagrange)**.**]{.amsthm-title} *The order of a subgroup")
    -- On a line of its own: the line break after it goes with it.
    has(out, "[**Theorem 2** (A note on a line of its own)**.**]{.amsthm-title} *The body.*")
    -- In a paragraph of its own: the paragraph goes, and the heading takes
    -- a paragraph of its own before the list, as without a note.
    -- (pandoc 3.1.1 indents a list item further.)
    has(out, "[**Theorem 3** (A note before a list)**.**]{.amsthm-title}\n\n-")
    -- pandoc has read it with the document: math and references in it.
    has(out, "(A note before a display, with $x$ and Theorem\u{a0}[1](#lagrange))**.**]{.amsthm-title} $$x = 1$$")
    -- The span's other attributes are ignored.
    has(out, "[**Theorem 5** (Other attributes)**.**]{.amsthm-title} *are ignored.*")
    -- A span with class info elsewhere is an ordinary span.
    has(out, "[**Theorem 6.**]{.amsthm-title} *A* [*later* *span*]{.info}")
    has(out, "[**Theorem 7.**]{.amsthm-title} *An empty note is no note.*")
    has(out, "[**Theorem 10.**]{.amsthm-title} *A blank note is no note.*")
    -- A proof's note is its heading.
    has(out, "[*Proof of Theorem\u{a0}[1](#lagrange)**.*]{.amsthm-title} Obvious.")
    has(out, "[**Theorem 8** (Outer)**.**]{.amsthm-title} *Outer.*")
    has(out, "[**Theorem 9** (Inner)**.**]{.amsthm-title} *Inner.*")
    lacks(out, "{.info}]")
    lacks(out, "#n")
  end)

  it("is the optional argument in LaTeX", function()
    local out = run("note-span.md", "-t latex")
    has(out, "\\begin{Theorem}[Lagrange]\\label{lagrange}\nThe order")
    has(out, "\\begin{Theorem}[A note on a line of its own]\nThe body.")
    has(out, "\\begin{Theorem}[A note before a list]\n\n\\begin{itemize}")
    has(out, "\\begin{Theorem}[{A note before a display, with \\(x\\) and Theorem~\\ref{lagrange}}]")
    has(out, "\\begin{Theorem}[Other attributes]\nare ignored.")
    has(out, "\\begin{Theorem}\nA {later span} is an ordinary span.")
    has(out, "\\begin{Theorem}\nAn empty note is no note.")
    has(out, "\\begin{Theorem}\nA blank note is no note.")
    has(out, "\\begin{proof}[{Proof of Theorem~\\ref{lagrange}}]\nObvious.")
    has(out, "\\begin{Theorem}[Inner]\nInner.")
  end)
end)

describe("the info attribute", function()
  it("is the note as plain text, with one warning for markup in any", function()
    for _, fmt in ipairs({ "markdown", "latex" }) do
      local out, err = run("note-attribute.md", "-t " .. fmt)
      has(out, "Fermat, little theorem (1640)")
      assert.are.equal(1, count(err, "the info attribute is plain text since amsthm v4"))
      has(err, 'so info="*Euler*" is shown as typed')
      has(err, "https://ickc.github.io/pandoc-amsthm/porting.html")
    end
    local out = run("note-attribute.md", "-t markdown")
    has(out, "[**Theorem 1** (Fermat, little theorem (1640))**.**]{.amsthm-title}")
    has(out, "[**Theorem 2** (\\*Euler\\*)**.**]{.amsthm-title}")
    out = run("note-attribute.md", "-t latex")
    has(out, "\\begin{Theorem}[*Euler*]")
  end)

  it("gives way to a span, with a warning", function()
    local out, err = run("note-attribute.md", "-t markdown")
    has(out, "[**Theorem 4** (the span)**.**]{.amsthm-title}")
    has(err, 'a note in both a leading [...]{.info} span and info="the attribute"; using the span')
    -- An empty span is no note: the attribute is, and nothing is warned.
    has(out, "[**Theorem 5** (the attribute)**.**]{.amsthm-title} *An empty span")
    assert.are.equal(1, count(err, "a note in both"))
  end)

  it("drops the spaces at its ends", function()
    local out = run("note-attribute.md", "-t markdown")
    has(out, "[**Theorem 6** (spaces at its end)**.**]{.amsthm-title}")
  end)
end)

describe("headings in the metadata", function()
  it("do not count as sections", function()
    local out = run("metadata-headings.md", "-N -s -t markdown")
    has(out, "[**Theorem 1.1.**]{.amsthm-title} *In section one.*")
    has(out, "See Theorem\u{a0}[1.1](#thm-one).")
    -- Environments there are still set, before the first section.
    has(out, "[**Theorem 0.1.**]{.amsthm-title} *In the abstract.*")
  end)
end)

describe("theorem bodies in LaTeX", function()
  it("go through the writer with the user's options", function()
    local out = run("natbib.md", "-t latex --natbib")
    has(out, "Outside a theorem, see \\citet{knuth}.")
    has(out, "\\begin{Theorem}[{as in \\citet{knuth}}]")
    has(out, "Inside a theorem, see \\citet{knuth}.")
    lacks(out, "@knuth")
  end)

  it("brace a note that may hold a ], so it does not end the note early", function()
    local out = run("natbib.md", "-t latex --natbib")
    has(out, "\\begin{Theorem}[{as in \\citet[p.~3]{knuth}}]")
    has(out, "\\begin{Theorem}[{on \\([0,1]\\)}]")
    -- The writer escapes brackets in text already.
    has(out, "\\begin{Theorem}[see {[}1{]}]")
    has(out, "\\begin{Theorem}[{with")
    has(out, "{x.png}}]")
  end)
end)

describe("a heading at the start or end of an environment", function()
  it("keeps a line of its own, as in LaTeX", function()
    local out = run("heading-edge.md", "-t markdown")
    has(out, "[**Theorem 1.**]{.amsthm-title}\n\n# *A heading*")
    has(out, "## The last heading\n\n[$\\quad\\Box$]{.amsthm-qed}\n:::")
  end)
end)

describe("heading counters", function()
  it("skip unnumbered headings", function()
    local out = run("unnumbered.md", "-t markdown -N")
    has(out, "**Theorem 2.1.**")
  end)

  it("start from --number-offset", function()
    local out = run("number-offset.md", "-t html -N --number-offset=4")
    has(out, "Theorem 5.1.")
  end)
end)

describe("metadata", function()
  it("takes a single value as a list of one", function()
    local out = run("scalar-meta.md", LATEX)
    has(out, "\\newtheorem{Main Theorem}{Main Theorem}\n")
    lacks(out, "\\newtheorem{ }")
    out = run("scalar-meta.md", "-t markdown -N")
    has(out, "**Main Theorem 1.1.**")
  end)

  it("drops an unsupported parent_counter", function()
    local out, err = run("bad-parent-counter.md", LATEX)
    has(err, "unsupported parent_counter foo")
    has(out, "\\newtheorem{Theorem}{Theorem}\n")
    lacks(out, "[foo]")
  end)

  it("of the wrong shape is ignored with a warning naming it, not an error", function()
    for _, fmt in ipairs({ "markdown", "latex" }) do
      local out, err = run("meta-shapes.md", "-t " .. fmt)
      has(err, "[amsthm] warning: name_to_text is not a map from names to their text; ignoring it")
      has(err, "[amsthm] warning: qed_symbol is not math or text; ignoring it")
      has(out, "Obvious.")
    end
  end)

  it("defines the environments of a map in a fixed order", function()
    local out = run("map-order.md", LATEX)
    has(out, table.concat({
      "\\newtheorem{Axiom}{Axiom}",
      "\\newtheorem{Rule}[Axiom]{Rule}",
      "\\newtheorem{Claim}{Claim}",
      "\\newtheorem{Fact}[Claim]{Fact}",
      "\\newtheorem{Theorem}{Theorem}",
      "\\newtheorem{Lemma}[Theorem]{Lemma}",
      "\\newtheorem{Zed}{Zed}",
      "\\newtheorem{Why}[Zed]{Why}",
    }, "\n"))
  end)
end)

describe("classes", function()
  it("may repeat an environment", function()
    local out = run("duplicate-class.md", "-t markdown")
    has(out, "[**Theorem 1.**]{.amsthm-title} *The same class twice is still a theorem.*")
    out = run("duplicate-class.md", "-t latex")
    has(out, "\\begin{Theorem}\nThe same class twice is still a theorem.\n\\end{Theorem}")
  end)

  it("naming two environments are left alone, with one warning", function()
    for _, fmt in ipairs({ "markdown", "latex" }) do
      local out, err = run("duplicate-class.md", "-t " .. fmt)
      assert.are.equal(1, count(err, "multiple environments found: Theorem, Lemma"))
      has(out, "Two environments: left alone, with a warning.")
      lacks(out, "\\begin{Theorem}\nTwo")
      lacks(out, "\\begin{Lemma}")
      lacks(out, "Lemma 1")
    end
  end)
end)

describe("a metadata key", function()
  it("drops a backslash before punctuation, as the same name in a list does", function()
    local out = run("escaped-keys.md", LATEX)
    has(out, "\\newtheorem*{Claim}{Big Claim}")
    has(out, "\\newtheorem*{Aside}{Aside}")
    lacks(out, "\\*")
    out = run("escaped-keys.md", "-t markdown")
    has(out, "[**Big Claim.**]{.amsthm-title}")
    has(out, "[**Aside.**]{.amsthm-title}")
  end)
end)

describe("a name listed under an unnumbered environment", function()
  it("is numbered on its own, with a warning, as there is no counter to share", function()
    local out, err = run("unnumbered-shared.md", LATEX)
    has(out, "\\newtheorem*{Aside}{Aside}\n\\newtheorem{Remark}{Remark}\n")
    lacks(out, "[Aside")
    has(err, "Aside is unnumbered, so it has no counter for Remark to share")
    out = run("unnumbered-shared.md", "-t markdown")
    has(out, "[**Remark 1.**]{.amsthm-title} *Numbered on its own.*")
    has(out, "[**Remark 2.**]{.amsthm-title} *Again.*")
  end)
end)

describe("a reference to an environment", function()
  it("names it, but with a - before the @, in LaTeX", function()
    local out, err = run("named-ref.md", LATEX)
    has(out, "By Theorem~\\ref{euler}, (Lemma~\\ref{nz}), Klein's Lemma~\\ref{kl}, \\ref{kl}")
    has(out, "and Theorem~\\ref{Cap}, @Nz, @Nz, @Unknown.")
    -- v3's @Nz for @nz: warned about once.
    has(err, "@Nz is no environment; since amsthm v4, @nz gives the name and the number")
    assert.are.equal(1, count(err, "[amsthm] warning"))
  end)

  it("does so in other output", function()
    local out = run("named-ref.md", "-t html")
    -- The bodies are text, not a list ("A." would be one).
    has(out, '<strong>Theorem 1.</strong></span> <em>First.</em></p>')
    has(out, 'By Theorem\u{a0}<a href="#euler">1</a>, (Lemma\u{a0}<a href="#nz">2</a>)')
    has(out, 'Klein\u{2019}s Lemma\u{a0}<a href="#kl">1</a>, <a href="#kl">1</a>')
    has(out, 'and Theorem\u{a0}<a href="#Cap">3</a>, ')
  end)
end)

describe("name_to_text for proof", function()
  it("sets \\proofname in LaTeX, after babel", function()
    local out = run("proof-name.md", LATEX)
    has(out, "\\AtBeginDocument{\\renewcommand{\\proofname}{Beweis}}")
  end)

  it("names the proof in other output", function()
    local out = run("proof-name.md", "-t markdown")
    has(out, "[*Beweis.*]{.amsthm-title} Klar.")
  end)

  it("is no name when empty, as for any other environment", function()
    local out = run("proof-name-empty.md", LATEX)
    lacks(out, "\\proofname")
    out = run("proof-name-empty.md", "-t markdown")
    has(out, "[*Proof.*]{.amsthm-title} Obvious.")
  end)
end)

describe("a reference in the italic body of a plain theorem", function()
  it("is italic, and upright from \\eqref", function()
    local out = run("italic-ref.md", "-t markdown")
    has(out, "*By Theorem\u{a0}[1](#a), [1](#a), (Theorem\u{a0}[1](#a)), [1](#a) and* ([1](#a))*;*")
    -- Upright inside emphasis, as \\emph makes it in LaTeX.
    has(out, "by Theorem\u{a0}[1](#a)*.*")
    -- The body of other styles is upright.
    has(out, "By Theorem\u{a0}[1](#a).")
  end)
end)

describe("a reference to an unnumbered environment", function()
  it("is written as \\ref in LaTeX, as a LaTeX author would, with a warning", function()
    local out, err = run("unnumbered-ref.md", LATEX)
    has(out, "See Theorem~\\ref{euler}, Main Theorem~\\ref{main}, \\ref{main} and \\ref{main}.")
    has(err, "unnumbered environment main")
    assert.are.equal(1, count(err, "[amsthm] warning"))
  end)

  it("is left unresolved in other output, with a warning", function()
    local out, err = run("unnumbered-ref.md", "-t markdown")
    has(out, "See Theorem\u{a0}[1](#euler), @main, [-@main] and `\\ref{main}`{=tex}.")
    has(err, "unnumbered environment main")
  end)
end)

describe("a reference in the note of a proof", function()
  it("is italic like the note, or upright like \\eqref", function()
    local out = run("proof-note.md", "-t markdown")
    has(out, "[**Theorem 1.**]{.amsthm-title} *First.*")
    has(out, "[*Proof of Theorem\u{a0}[1](#euler), see* ([1](#euler))*.*]{.amsthm-title}")
  end)
end)

describe("the end-of-proof symbol", function()
  it("is math, so that it renders in every format, LaTeX included", function()
    local out = run("proof-note.md", "-t markdown")
    has(out, "Obvious.[$\\quad\\Box$]{.amsthm-qed}")
  end)
end)

-- Each expectation below is what amsthm prints for the same document in
-- LaTeX, with the same options.
describe("theorem numbers follow LaTeX's section numbering", function()
  local function numbers(out)
    local found = {}
    for n in out:gmatch("Theorem ([%dIVX.]+)%.") do found[#found + 1] = n end
    return table.concat(found, " ")
  end

  it("without -N: sections step no counter", function()
    local out, err = run("section-numbering.md", "-t plain")
    assert.are.equal("0.1 0.2 0.3", numbers(out))
    has(err, "sections that are not numbered")
  end)

  it("with -N", function()
    local out, err = run("section-numbering.md", "-t plain -N")
    assert.are.equal("1.1 2.1 2.2", numbers(out))
    lacks(err, "warning")
  end)

  it("below secnumdepth: those headings step no counter", function()
    local out = run("section-numbering.md", "-t plain -N -V secnumdepth=0 " ..
      "-M documentclass=book --top-level-division=chapter")
    assert.are.equal("1.0.1 2.0.1 2.0.2", numbers(out))
  end)

  it("with parts: a part is not in a chapter's number, nor resets it", function()
    local out = run("part-chapter.md", "-t plain -N --top-level-division=part")
    assert.are.equal("0.1 1.1 1.2", numbers(out))
  end)

  it("within parts: a part is numbered in Roman numerals", function()
    local out = run("part-part.md", "-t plain -N --top-level-division=part")
    assert.are.equal("I.1 II.1 II.2", numbers(out))
  end)
end)

describe("swapnumbers", function()
  it("is \\swapnumbers before the environments in LaTeX", function()
    local out = run("swapnumbers.md", LATEX)
    has(out, "\\swapnumbers\n\\theoremstyle{plain}")
  end)

  it("puts the number first, in the heading font, in other output", function()
    local out = run("swapnumbers.md", "-t markdown")
    has(out, "[**1\u{a0}Theorem** (Euler)**.**]{.amsthm-title} *First.*")
    -- Unlike after the name, the number is not upright in an italic heading.
    has(out, "[*1\u{a0}Case.*]{.amsthm-title} Second.")
    has(out, "[*Note.*]{.amsthm-title} Third.")
  end)
end)

describe("qed_symbol", function()
  it("sets \\qedsymbol in LaTeX", function()
    local out = run("qed-symbol.md", LATEX)
    has(out, "\\renewcommand{\\qedsymbol}{\\ensuremath{\\blacksquare}}")
  end)

  it("ends a proof in other output", function()
    local out = run("qed-symbol.md", "-t markdown")
    has(out, "Obvious.[$\\quad\\blacksquare$]{.amsthm-qed}")
  end)

  it("may be given as raw TeX", function()
    local out = run("qed-symbol-raw.md", "-t markdown")
    has(out, "Obvious.[$\\quad\\blacksquare$]{.amsthm-qed}")
  end)
end)

describe("\\qedhere", function()
  it("passes through to amsthm in LaTeX", function()
    local out = run("qedhere.md", LATEX)
    has(out, "x = 1. \\qedhere")
    has(out, "two \\qedhere")
  end)

  it("puts the symbol there, and not at the end, in other output", function()
    local out = run("qedhere.md", "-t markdown")
    -- In math, amsthm's \mathqed: \quad\qedsymbol in place.
    has(out, "$$x = 1. \\quad\\Box$$\n:::")
    -- In text, \qed, which takes the space before it away.
    has(out, " two[$\\quad\\Box$]{.amsthm-qed}\n:::")
    -- A nested proof has a \qedhere of its own; the outer one still ends.
    has(out, "Inner.[$\\quad\\Box$]{.amsthm-qed}")
    has(out, "Outer.[$\\quad\\Box$]{.amsthm-qed}")
    assert.are.equal(4, count(out, "\\Box"))
  end)
end)

describe("parent_counter per environment", function()
  local ARGS = " -N --top-level-division=chapter"

  it("gives each \\newtheorem its own parent in LaTeX", function()
    local out, err = run("parent-counter-map.md", LATEX .. ARGS)
    has(out, "\\newtheorem{Theorem}{Theorem}[section]")
    has(out, "\\newtheorem{Lemma}[Theorem]{Lemma}")
    has(out, "\\newtheorem{Conjecture}{Conjecture}\n")
    has(out, "\\newtheorem{Remark}{Remark}[chapter]")
    has(err, "Lemma shares the counter of Theorem")
  end)

  it("numbers each within its own parent in other output, as amsthm does", function()
    local out = run("parent-counter-map.md", "-t plain" .. ARGS)
    local found = {}
    for n in out:gmatch("%u%l+ ([%d.]+)%.") do found[#found + 1] = n end
    -- The numbers amsthm prints for this document.
    assert.are.equal("1.1.1 1.1.2 1 1.1 1.2.1 2 1.2 2.0.1 3 2.1",
      table.concat(found, " "))
  end)
end)

describe("styles", function()
  it("are \\newtheoremstyle in LaTeX", function()
    local out = run("styles.md", LATEX)
    -- \normalfont for an upright heading, not {}, which is the body font.
    has(out, "\\newtheoremstyle{aside}{}{}{\\itshape}{}{\\normalfont}{.}{ }{}\n" ..
      "\\newtheoremstyle{claim}{}{}{\\normalfont}{}{\\bfseries\\itshape}{}{ }{}\n" ..
      "\\newtheoremstyle{note}{6pt}{}{\\itshape}{}{\\scshape}{:}{\\newline}{}\n" ..
      "\\theoremstyle{plain}")
    has(out, "\\theoremstyle{note}\n\\newtheorem{Observation}{Observation}")
  end)

  it("set the heading and body in other output, as amsthm does", function()
    local out = run("styles.md", "-t markdown")
    -- The number upright, the note in the note font, then a new line.
    has(out, "[[Observation]{.smallcaps} 1 (with a note)[:]{.smallcaps}]{.amsthm-title}\\\n")
    has(out, "*The body in italics, citing Observation\u{a0}[1](#o) and (Observation\u{a0}[1](#o)).*")
    has(out, "[***Claim***]{.amsthm-title} The body upright.")
    has(out, ".amsthm .amsthm-note")
  end)

  it("apply a bold body to \\eqref too, which undoes only a shape", function()
    local out, err = run("styles-bad.md", "-t markdown")
    has(out, "**Bold, and so are Shout\u{a0}[1](#s) and (Shout\u{a0}[1](#s)).**")
    -- Bold in a bold body stays bold, as \textbf in \bfseries does.
    has(out, "**Still bold.**")
    has(err, "a style cannot be called css")
    has(err, "unknown font huge in style loud")
  end)
end)

describe("a reference to several environments", function()
  it("is one pair of parentheses in LaTeX, or the numbers alone", function()
    local out = run("multi-ref.md", LATEX)
    has(out, "Second, by (Theorem~\\ref{a}; Theorem~\\ref{b}).")
    has(out, "Theorems \\ref{a}, \\ref{b}, and")
  end)

  it("is the same in other output, with linked numbers", function()
    local out, err = run("multi-ref.md", "-t markdown")
    has(out, "*Second, by (Theorem\u{a0}[1](#a); Theorem\u{a0}[2](#b)).*")
    has(out, "Theorems [1](#a), [2](#b), and [@a; @knuth] and [@a; @m].")
    has(err, "mixes environments with other keys, and is left to citeproc: [@a; @knuth]")
    has(err, "unnumbered environment m")
    has(out, "Affixed: (see Theorem\u{a0}[1](#a); Theorem\u{a0}[2](#b), p.")
  end)
end)

describe("a reference to one environment with a prefix or suffix", function()
  it("keeps them, as a citation does", function()
    local out, err = run("affixed-ref.md", "-t markdown")
    -- The markdown writer joins "p." to the number with a no-break space.
    has(out, "One: (see Theorem\u{a0}[1](#a)), (Theorem\u{a0}[1](#a), p.\u{a0}3), " ..
      "Theorem\u{a0}[1](#a) (p.\u{a0}3), [1](#a), p.\u{a0}3 and [@A].")
    has(err, "@A is no environment")
    out = run("affixed-ref.md", "-t latex")
    has(out, "One: (see Theorem~\\ref{a}), (Theorem~\\ref{a}, p.~3), " ..
      "Theorem~\\ref{a} (p.~3), \\ref{a}, p.~3 and {[}@A{]}.")
  end)

  -- (pandoc 3.1.1 reads a bare `-@a` as a hyphen and `@a`)
  local reads_bare = pandoc.read("-@a").blocks[1].content[1].t == "Cite"
  if reads_bare then it("keeps a locator after the bare number in parentheses", function()
    local out = run("bare-number-ref.md", "-t markdown")
    has(out, "Locators: [1](#a) (p.\u{a0}3), [1](#a) (p.\u{a0}3; Theorem\u{a0}[2](#b)) " ..
      "and [1](#a) (Theorem\u{a0}[2](#b)).")
    has(out, "Without: [1](#a), and [1](#a), [2](#b).")
    has(out, "*Italic: [1](#a) (p.\u{a0}3).*")
    out = run("bare-number-ref.md", "-t latex")
    has(out, "Locators: \\ref{a} (p.~3), \\ref{a} (p.~3; Theorem~\\ref{b}) " ..
      "and \\ref{a} (Theorem~\\ref{b}).")
  end) end

  it("is all in the font of the text around it", function()
    local out = run("affixed-ref.md", "-t markdown")
    has(out, "*Italic: (see *really* Theorem\u{a0}[1](#a), p.\u{a0}3) and [1](#a).*")
  end)
end)

-- The examples on the documentation site, which people learn from: each
-- must run without a warning from the filter, in LaTeX and other output.
describe("the documentation's examples", function()
  local p = assert(io.popen("ls docs/examples/*.md"))
  for path in p:lines() do
    it(path .. " runs cleanly", function()
      for _, args in ipairs({ LATEX .. " -N", "-t html -N" }) do
        local err_path = os.tmpname()
        local out = assert(io.popen("pandoc -L " .. FILTER .. " " .. path ..
          " --wrap=none " .. args .. " 2>" .. err_path, "r"))
        out:read("*a")
        local ok = out:close()
        local f = assert(io.open(err_path, "r"))
        local err = f:read("*a")
        f:close()
        os.remove(err_path)
        assert(ok, path .. " failed to render with " .. args .. ":\n" .. err)
        -- The filter's own warnings; pandoc's (such as texmath's, which
        -- varies by version) are not about the examples.
        lacks(err, "[amsthm]")
      end
    end)
  end
  p:close()
end)
