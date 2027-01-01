# pandoc-amsthm

[![Test](https://github.com/ickc/pandoc-amsthm/actions/workflows/test.yml/badge.svg)](https://github.com/ickc/pandoc-amsthm/actions/workflows/test.yml)
[![GitHub release](https://img.shields.io/github/v/release/ickc/pandoc-amsthm)](https://github.com/ickc/pandoc-amsthm/releases)
[![License](https://img.shields.io/github/license/ickc/pandoc-amsthm)](https://github.com/ickc/pandoc-amsthm/blob/main/LICENSE)

A Lua filter that gives [Pandoc](https://pandoc.org) and
[Quarto](https://quarto.org) the theorem environments of the LaTeX
[`amsthm`](https://ctan.org/pkg/amsthm) package. You declare the
environments once in the document's metadata, and write them as
[fenced divs](https://pandoc.org/MANUAL.html#divs-and-spans).

- LaTeX and Beamer output uses `amsthm` itself: the filter emits
  `\newtheorem`, `\theoremstyle` and `\begin{…}…\end{…}`.
- Any other output (HTML, EPUB, Markdown, …) gets the same numbering,
  styles and cross-references, computed by the filter.

**If you know LaTeX,** the
[guide for LaTeX users](https://ickc.github.io/pandoc-amsthm/latex.html)
is one page with each `amsthm` construct and what to write instead, and
a set of environments to start from. It is also the shortest way to
teach the syntax to an agent.

**For figures, tables, equations, listings and sections too,** there is
[pandoc-xref](https://github.com/ickc/pandoc-xref), a superset of this
filter with the same syntax.

**Learn by example:** the [examples](https://ickc.github.io/pandoc-amsthm/examples.html)
are short documents, one per topic ([basics](https://ickc.github.io/pandoc-amsthm/examples/basics.html),
[cross-references](https://ickc.github.io/pandoc-amsthm/examples/cross-references.html),
[numbering](https://ickc.github.io/pandoc-amsthm/examples/numbering.html),
[proofs](https://ickc.github.io/pandoc-amsthm/examples/proofs.html),
[styles](https://ickc.github.io/pandoc-amsthm/examples/styles.html),
[swapped numbers](https://ickc.github.io/pandoc-amsthm/examples/swapnumbers.html)),
each shown with its Markdown, the LaTeX the filter writes, and the PDF
amsthm typesets from it. Their sources are in
[`docs/examples/`](https://github.com/ickc/pandoc-amsthm/tree/main/docs/examples).

## Installation

Pandoc 3.1.1 or later is required.

**Pandoc**: download `amsthm.lua` from the
[latest release](https://github.com/ickc/pandoc-amsthm/releases/latest)
and pass it with `-L`:

```sh
pandoc -L amsthm.lua input.md -N -o output.html
```

**Quarto**: install the extension into your project,

```sh
quarto add ickc/pandoc-amsthm
```

then list it in the document or project metadata:

```yaml
filters:
  - amsthm
```

## Usage

Declare environments under `amsthm` in the metadata, grouped by
`amsthm` theorem style:

```yaml
---
amsthm:
  plain:
    - Theorem:        # Theorem has its own counter,
        - Lemma       # which Lemma and Corollary share
        - Corollary
    - Conjecture\*    # a trailing * makes it unnumbered
    - KL
  definition:
    - Definition
  remark:
    - Case
  name_to_text:
    KL: Klein's Lemma
  parent_counter: section
---
```

Then use each name as the class of a div. A note, the text in
parentheses after the number (`\begin{Theorem}[Euler]` in LaTeX), is a
span with class `info` at the very start of the div:

```markdown
::: {#thm:euler .Theorem}
[Euler]{.info} $e^{i\pi} + 1 = 0$.
:::

As @thm:euler shows, … and see also [@thm:euler].

::: proof
Obvious.
:::
```

`proof` is always defined. Names containing spaces become classes with
underscores: `Main Theorem` is written as `::: Main_Theorem`.

The note is Markdown like the rest of the document, read by pandoc with
it: emphasis, math and references work in it. It is the first thing in
the div's first paragraph, or a paragraph of its own before a list or a
display; the space or line break after it is not part of the body. A
span with class `info` anywhere else is an ordinary span, and the note
span's own identifier, other classes and attributes are ignored. An
empty or blank span, `[]{.info}`, gives no note. A
proof's note replaces its heading: `[Proof of @euler]{.info}`. Without
the filter, a note reads as the start of the paragraph.

The `info` attribute of v3, `::: {.Theorem info="Euler"}`, still gives a
note, as plain text: markup in it is shown as typed, with a warning (see
[Migrating from v3](#migrating-from-v3)).

A proof ends with its symbol. When it ends in a display or a list,
write `\qedhere` where the symbol should go, as in LaTeX:
`$$x = 1. \qedhere$$`, or `- last item \qedhere`.

### Options

| Key                       | Meaning |
| ------------------------- | ------- |
| `plain`, `definition`, `remark` | Environments in that style. An entry is a name, or a map from a name to the names that share its counter. An unnumbered name has no counter to share, so the names under it are numbered on their own, with a warning. |
| `name_to_text`            | Displayed text for a name, when it differs from the name. Keyed by the name as it appears in the list above, including a trailing `*`, written `\*` there or not. The key `proof` renames the proof (`\proofname` in LaTeX). An empty text leaves the name as it is. |
| `parent_counter`          | Number theorems within this LaTeX sectioning unit (`part`, `chapter`, `section`, …). Either one unit for every environment, or a map from an environment's name to its unit, such as `{Theorem: section, Remark: chapter}`, leaving the others numbered through the document. An environment that shares a counter is numbered within that counter's unit. |
| `counter_depth`           | Non-LaTeX only: how many heading levels prefix the theorem number, for every environment. By default it follows each environment's `parent_counter` and `--top-level-division`, so both kinds of output number alike; without `parent_counter` it is `0`, numbering theorems through the document. |
| `counter_ignore_headings` | Headings that do not advance the counters, such as `List of Figures` added by pandoc-crossref. |
| `qed_symbol`              | The end-of-proof symbol, as math: `$\blacksquare$` (or just `\blacksquare`). Sets `\qedsymbol` in LaTeX. The default is `\Box`, the same box as amsthm's `\openbox`. |
| `swapnumbers`             | `true` puts the number before the name, "1.1 Theorem", as `\swapnumbers` does. |
| `styles`                  | Styles of your own, as `\newtheoremstyle`; see [Styles](#styles). |
| `css`                     | `false` leaves out the stylesheet described under [Styling HTML](#styling-html). |

### Styles

Besides amsthm's `plain`, `definition` and `remark`, define styles under
`styles`, then list environments under each style's name as for the
built-in ones:

```yaml
amsthm:
  styles:
    note:
      headfont: smallcaps   # bold, italic, smallcaps, normal, or a list
      bodyfont: italic
      headpunct: ":"
      headspace: newline    # " ", newline, or a length such as 0.5em
      above: 6pt            # LaTeX only, as are below and indent
  note: [Observation]
```

In LaTeX this is `\newtheoremstyle{note}{6pt}{}{\itshape}{}{\scshape}{:}{\newline}{}`.
Other output sets the heading and body in the same fonts, with the number
upright as amsthm does; a length for `headspace` becomes a space there.
Settings left out are as for a theorem in amsthm: a bold heading, a
period and a space after it, and the body in the normal font. A style
cannot take the name of an option such as `css`.

### Cross-references

Give the div an identifier and cite it. Each part of the citation means
what it does for a paper: `@` is the name in the sentence, brackets are
parentheses, and `-` leaves the name out.

| You write             | You get                          | In LaTeX                                 |
| --------------------- | -------------------------------- | ---------------------------------------- |
| `@euler`              | Theorem 1                        | `Theorem~\ref{euler}`                    |
| `[@euler]`            | (Theorem 1)                      | `(Theorem~\ref{euler})`                  |
| `[-@euler]`           | 1                                | `\ref{euler}`                            |
| `-@euler [p. 2]`      | 1 (p. 2)                         | `\ref{euler} (p.~2)`                     |
| `[see @euler, p. 2]`  | (see Theorem 1, p. 2)            | `(see Theorem~\ref{euler}, p.~2)`        |
| `[@euler; @nz]`       | (Theorem 1; Lemma 2)             | `(Theorem~\ref{euler}; Lemma~\ref{nz})`  |
| `Theorems [-@a; -@b]` | Theorems 1, 2                    | `Theorems \ref{a}, \ref{b}`              |

The name is the one you declared (`name_to_text`), so it stays right if
the environment changes later. Raw `\ref{id}` and `\eqref{id}` work too,
and give the number, and the number in parentheses. References may come
before the environment they point to. In other output than LaTeX only
the number is a link, as hyperref makes `\ref`.

pandoc 3.1.1, the oldest supported, reads `-@euler` outside brackets as a
hyphen and `@euler`.

A citation of environments together with bibliography keys,
`[@euler; @knuth]`, is left to citeproc, with a warning.

A reference to an unnumbered environment prints nothing meaningful in
LaTeX, which gives the last number set before it, usually the
section's. LaTeX output keeps the `\ref`, as written; other output
leaves it unresolved. The filter warns about it either way.

### Tips

- Pass `-N` (`--number-sections`) with `parent_counter`. Without it,
  LaTeX steps no section counter and numbers theorems 0.1, 0.2, …;
  other output does the same, and the filter warns. Theorem numbers
  also follow `secnumdepth` and parts (`--top-level-division=part`) as
  LaTeX does: a part is not in a chapter's number and does not restart
  it.
- LaTeX output loads `amsthm` and defines the environments through
  `header-includes`, so it needs a standalone document (`-s`, or any
  PDF output).

### Styling HTML

Each environment is a div with classes `amsthm` and `amsthm-<style>`
(`amsthm-plain`, `amsthm-definition`, `amsthm-remark`, `amsthm-proof`),
its heading is a span with class `amsthm-title`, and the end-of-proof
symbol is a span with class `amsthm-qed`. The filter adds the little
CSS it needs to HTML output itself, as a `:where()` rule of zero
specificity, so a rule of your own always wins no matter where your
stylesheet sits. `css: false` leaves it out altogether.

### Known limitations

In LaTeX output `amsthm` does the typesetting; in other output the
filter rebuilds the same result from Pandoc's elements (see
[the design notes](https://ickc.github.io/pandoc-amsthm/design.html)). Some things cannot be expressed that way:

- **Language.** In LaTeX, babel translates "Proof" into the document's
  `lang`, as "Beweis" for `lang: de`. Other output always says
  "Proof". Set `name_to_text: {proof: Beweis}` to name it in both.
- **The end-of-proof symbol** cannot be pushed to the right margin.
  The CSS does this in HTML. With `\qedhere` in a display, it follows
  the formula, where amsthm puts it at the margin as the equation's tag.
- **Vertical space** around environments is left to the output format,
  as are a style's `above`, `below` and `indent`; a length for its
  `headspace` becomes an ordinary space.
- **Section numbering under Quarto.** Quarto numbers HTML sections
  itself and does not tell the filter whether `number-sections` is on,
  so HTML output always numbers theorems within the sections, as if it
  were.
- **A list or code block that starts an environment** runs in to its
  heading in LaTeX, as `amsthm` sets environments as lists; other
  output starts it on a new line.

## Paper cuts when composing with Quarto

Quarto has a theorem system of its own, and it claims syntax this
filter has used since 2016. Quarto converts two kinds of div into its
own theorems before any user filter runs, and that pass cannot be
switched off:

- divs whose class is `proof`, `remark` or `solution`, labelled with a
  `name` attribute rather than a note span;
- divs whose identifier starts with `thm-`, `lem-`, `cor-`, `prp-`,
  `cnj-`, `def-`, `exm-` or `exr-`.

The extension works around the first: it runs before Quarto's own
processing (`at: pre-ast`), and drops the `proof`, `remark` and
`solution` classes from environments it has already handled, so Quarto
does not add a second heading. The `amsthm-<style>` class still says
what each environment is.

The second is yours to avoid:

- **Do not give an amsthm environment an identifier starting with one
  of Quarto's prefixes.** `::: {#thm-euler .Theorem}` comes out as
  "Theorem 1 Theorem 1.", because Quarto numbers it again. Use any
  other identifier, such as `#euler` or `#thm:euler`.
- **Do not mix Quarto's theorems with this filter's in one document.**
  The two keep separate counters, so the numbering would be wrong.

## Migrating from v3

Version 4 takes a note from a leading span, `[Euler]{.info}`, which
pandoc reads with the rest of the document, instead of the `info`
attribute, whose Markdown the filter read itself. So the filter no
longer calls pandoc's reader, and runs where filters are sandboxed.

A note of plain text in the attribute still works. One with markup in
it, such as emphasis, math, a citation or an apostrophe, is shown as
typed, with a warning. The
[porting guide](https://ickc.github.io/pandoc-amsthm/porting.html)
rewrites a document's notes as spans with `amsthm-port-v4.lua`, a filter
attached to each release, so that its output stays as it was.

## Migrating from v2

Version 2 and earlier were a Python package built on
[panflute](https://github.com/sergiocorreia/panflute). The Lua filter
needs nothing besides Pandoc, and the input syntax is unchanged.

| v2 (Python)          | v3 (Lua)                                   |
| -------------------- | ------------------------------------------ |
| `pip install amsthm` | download `amsthm.lua`, or `quarto add`     |
| `pandoc -F amsthm`   | `pandoc -L amsthm.lua`                     |
| Pandoc ≥ 2.14        | Pandoc ≥ 3.1.1                             |

Also changed in v3:

- LaTeX: `amsthm` is loaded for you. Remove your own
  `\usepackage{amsthm}` if you like; it does no harm. The
  environment definitions moved from the start of the body to the
  preamble.
- `counter_depth` now defaults to match `parent_counter` rather than
  `0`. Set `counter_depth: 0` to keep the old numbering.
- HTML: environments carry the classes above, and the end-of-proof
  symbol is a span with a class instead of an inline style.

## Development

Everything is provisioned by [pixi](https://pixi.sh):

```sh
pixi run test         # all specs, under pandoc's bundled Lua
pixi run gen-golden   # regenerate tests/model-{latex.tex,target.md}
pixi run -e pandoc-min test   # against the oldest supported pandoc
pixi run para-install # once per machine: para (the site generator) into ~/.local/opt/para
para trust docs       # once: the docs run their own filters (~/.local/opt/para/bin/para)
pixi run docs         # build the site into docs/output, with para
# the examples' PDFs need LuaLaTeX with selnolig on PATH (e.g. TeX Live)
```

See [the design notes](https://ickc.github.io/pandoc-amsthm/design.html) for how features are designed and checked:
LaTeX output first, then the same result built from Pandoc's AST for
every other format.

The filter is `_extensions/amsthm/amsthm.lua`, and the porting filter
`tools/amsthm-port-v4.lua`. Specs under `spec/` use
[busted](https://lunarmodules.github.io/busted/) syntax and run through
a small built-in shim, so no Lua packages are needed.
