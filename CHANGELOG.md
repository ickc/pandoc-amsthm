# Changelog

## Unreleased

- `-@a [p. 3]`, the number in the sentence with a locator, is "1 (p. 3)",
  as `@a [p. 3]` is "Theorem 1 (p. 3)"; it was "1p. 3".

## v4.0.0

- **Breaking:** a reference reads as a citation of a paper does. `@a` is
  "Theorem 1" (it was "1"), `[@a]` is "(Theorem 1)" (it was "(1)"), and
  `[-@a]` is "1". A prefix or locator is printed, `[see @a, p. 2]` giving
  "(see Theorem 1, p. 2)", and `[@a; @b]` is "(Theorem 1; Theorem 2)".
  `@A` for `@a`, which asked for the name, is gone, with a warning. Raw
  `\ref` and `\eqref` are as they were. `amsthm-port-v4.lua` rewrites a
  document's references with its notes.
- **Breaking:** the note of a theorem or proof is a span with class
  `info` at the start of the environment, `[Lagrange]{.info} The order
  of …`, which pandoc reads with the rest of the document, rather than
  the `info` attribute, whose Markdown the filter read itself. The
  attribute still gives a note, as plain text: one with markup, such as
  emphasis, math, a citation or an apostrophe, is shown as typed, with a
  warning once per document; the spaces at its ends are dropped, and an
  empty or blank span leaves the note to it. `amsthm-port-v4.lua`,
  attached to the release, ports a document; see
  [Porting to v4](https://ickc.github.io/pandoc-amsthm/porting.html).
- The filter no longer calls pandoc's Markdown reader, nor any reader,
  writer or program, so it runs where filters are sandboxed.
- Other output: a heading that starts an environment is no longer
  taken into the environment's heading, nor one that ends a proof given
  the end-of-proof symbol; each keeps a line of its own, as in LaTeX.
- Other output: a div of your own with an `amsthm-held` attribute,
  inside an environment whose style sets the body's font, is left alone;
  it used to be replaced with a copy of an environment nested there,
  which was then numbered twice.
- A metadata key is read as the same name in a list is: a backslash
  before punctuation is dropped. `name_to_text: {Conjecture\*: ...}`,
  keyed as the README writes `Conjecture\*` in a list, now names it, and
  a key such as `Aside\*: [Remark]` is the environment `Aside`, not
  `Aside\`, which broke LaTeX output.
- Names listed under an unnumbered environment, as in
  `Aside*: [Remark]`, are numbered on their own, with a warning: an
  unnumbered environment has no counter to share, and the LaTeX output
  (`\newtheorem{Remark}[Aside*]{Remark}`) did not compile.
- `name_to_text: {proof: ""}` leaves the proof's name as it is,
  "Proof" (and babel's in LaTeX), as an empty text does for any other
  environment. It named the proof "proof" in other output and nothing
  in LaTeX.
- `name_to_text` that is not a map, and `qed_symbol` that is neither
  math nor text, are ignored with a warning naming the key; they stopped
  the filter with Lua's own error (`bad argument #1 to 'for
  iterator'`), or pandoc's.

## v3.1.2

- A heading in the metadata no longer counts as a section. After
  pandoc-crossref, which leaves the titles of its lists there, theorem
  numbers outside LaTeX were three sections too high: 4.1 for 1.1.

## v3.1.1

- The filter stops with a clear error on pandoc older than 3.1.1.
- `_extension.yml` declares, for packagers, the pandoc versions the
  filter supports (`pandoc-required`) and the command that tests it
  (`pandoc-test`). Quarto ignores both keys.

## v3.1.0

Other output now follows what `amsthm` does in LaTeX more closely.
[The design notes](https://ickc.github.io/pandoc-amsthm/design.html) describe the approach, and `pixi run bake`
compares the two renderings.

- Cross-references link to the environment in HTML and other non-LaTeX
  output. As hyperref does for `\ref`, only the number is a link
  ([#21](https://github.com/ickc/pandoc-amsthm/issues/21)).
- `@Euler`, with the first letter of the identifier capitalised, puts
  the environment's name before the number: "Theorem 1", written
  `Theorem~\ref{euler}` in LaTeX. `[@Euler]` gives "(Theorem 1)"
  ([#22](https://github.com/ickc/pandoc-amsthm/issues/22)).
- Theorem numbers count sections as LaTeX does: without `-N` they are
  0.1, 0.2, … with a warning; headings deeper than `secnumdepth` do not
  count; with `--top-level-division=part`, parts neither appear in nor
  restart a chapter's number, and are Roman numerals when theorems are
  numbered within them.
- In italic text, such as the body of a plain theorem or the note of a
  proof, a reference from `@id` or `\ref` is italic, and one from
  `[@id]` or `\eqref` upright, as in LaTeX.
- The end-of-proof symbol is `$\quad\Box$`, amsthm's `\quad\openbox`,
  which renders in every format and stays on the line of the text before
  it; the Unicode ◻ was missing from LaTeX's default fonts.
- More of amsthm, in LaTeX and in other output alike:
  - `styles`, your own styles, as `\newtheoremstyle`: heading and body
    fonts, punctuation, and the space after the heading;
  - `parent_counter` per environment, `{Theorem: section, Remark:
    chapter}`, as `\newtheorem` takes a parent each;
  - `swapnumbers`, as `\swapnumbers`;
  - `qed_symbol`, to set `\qedsymbol`;
  - `\qedhere`, to put the symbol at the end of a display or list.
- `[@a; @b]` refers to several environments: `\eqref{a}, \eqref{b}`
  in LaTeX, "(1), (2)" elsewhere. With a prefix or locator it is left
  to citeproc.
- `name_to_text: {proof: ...}` renames the proof, setting `\proofname`
  in LaTeX.
- A reference to an unnumbered environment gets a warning.
- LaTeX: a theorem note holding math, raw TeX, an image or a citation
  with a locator, such as `info="on $[0,1]$"`, no longer ends at its first `]`.
- Markdown output: emphasis inside a plain theorem no longer leaves a
  stray `**`.
- An empty `amsthm:` key no longer stops the filter with an error.
- Documentation: [examples](https://ickc.github.io/pandoc-amsthm/examples.html),
  one short document per topic, each with its Markdown, its LaTeX and a
  PDF typeset by amsthm.
- README: a list of known limitations.

## v3.0.0

Rewritten as a Pandoc Lua filter. The input syntax is unchanged.

- **Breaking:** run it with `pandoc -L amsthm.lua` instead of
  `pandoc -F amsthm`. Get `amsthm.lua` from the GitHub releases; the
  `amsthm` Python package is deprecated.
- **Breaking:** requires Pandoc 3.1.1 or later.
- **Breaking:** LaTeX output loads `amsthm` itself and puts the
  environment definitions in `header-includes` rather than at the start
  of the body, so it needs a standalone document (`-s`).
- **Breaking:** `counter_depth` defaults to follow `parent_counter` and
  `--top-level-division`, so LaTeX and other output number alike. Set
  `counter_depth: 0` for the old default.
- **Breaking:** in HTML and other non-LaTeX output, environments get the
  classes `amsthm` and `amsthm-<style>`, the heading is wrapped in an
  `amsthm-title` span, and the end-of-proof symbol is an `amsthm-qed`
  span, styled by CSS that the filter adds to HTML output.
- Works as a Quarto extension: `quarto add ickc/pandoc-amsthm`. Under
  Quarto the filter runs before Quarto's own theorem processing and drops
  the `proof`, `remark` and `solution` classes it has handled, so Quarto
  does not add a second heading.
- New `css` option: `false` leaves out the stylesheet added to HTML.
- LaTeX output no longer defines each theorem label twice.
- Fixed, compared with v2: in LaTeX output, theorem bodies stay in the
  document instead of being rendered on their own, so citations
  (`--natbib`, `--biblatex`, citeproc), writer options and later filters
  apply inside them. Nested environments are numbered in document order
  and keep their own style in other output. Headings marked
  `.unnumbered` no longer step the theorem numbers, which also follow
  `--number-offset`. A single value such as `plain: Main Theorem` is
  read as one environment rather than one per character, and an
  unsupported `parent_counter` is dropped rather than passed to LaTeX.
  Plain-style theorems with long paragraphs are no longer slow.
- Documentation moved to <https://ickc.github.io/pandoc-amsthm>.

## v2.1.0

- Requires panflute 2.3.x, supporting pandoc 2.14.0.3–3.11.
- Requires Python 3.10 or later.
- Packaging: built with uv, developed with pixi, released to PyPI via
  trusted publishing with attestations.

## v2.0.0

Python implementation built on panflute.

## v1.2.3

First release, as a proof of concept.
