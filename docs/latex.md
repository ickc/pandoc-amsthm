---
title: For LaTeX users
name: pandoc-amsthm
description: Write amsthm's theorems, definitions, remarks and proofs, and references to them, in pandoc's Markdown, for the filter pandoc-amsthm. Each LaTeX construct with the Markdown that replaces it.
---

If you know LaTeX's `amsthm`, you know this filter. Below, each LaTeX
construct is followed by the Markdown to write instead. In LaTeX that
becomes the same commands again. In HTML, EPUB, Word and every other
format, you get the same numbers.

So do not write LaTeX's environments for these: pandoc drops raw LaTeX
from other formats. `\ref`, `\eqref` and `\qedhere` are the exception.

```sh
pandoc -L amsthm.lua --citeproc --number-sections paper.md -o paper.pdf
```

(This page is short on purpose. Its
[source](https://raw.githubusercontent.com/ickc/pandoc-amsthm/main/docs/latex.md)
works as it is as a `SKILL.md`, to teach the syntax to an agent.)

For figures, tables, equations, listings and sections in the same way,
there is [pandoc-xref](https://ickc.github.io/pandoc-xref/latex.html), a
superset of this filter: all that is below works there too.

# The preamble

LaTeX:

```latex
\usepackage{amsthm}
\theoremstyle{plain}
\newtheorem{Theorem}{Theorem}
\newtheorem{Lemma}[Theorem]{Lemma}
\newtheorem{Corollary}[Theorem]{Corollary}
\newtheorem{Proposition}{Proposition}
\newtheorem{Conjecture}[Proposition]{Conjecture}
\theoremstyle{definition}
\newtheorem{Definition}{Definition}
\theoremstyle{remark}
\newtheorem{Case}{Case}
```

Markdown, in the metadata at the top of the document. As in LaTeX,
nothing is declared until you do; this is a common set to start from:

```yaml
amsthm:
  plain:
    - Theorem:
        - Lemma
        - Corollary
    - Proposition:
        - Conjecture
  definition:
    - Definition
  remark:
    - Case
```

That is a style, the names in it, and under a name those that share its
counter. More of the preamble:

| LaTeX | Under `amsthm` in the metadata |
| ----- | ------------------------------ |
| `\newtheorem*{Remark}{Remark}` | `Remark\*` in the list of names |
| `\newtheorem{KL}{Klein's Lemma}` | `KL` in the list, and `name_to_text: {KL: Klein's Lemma}` |
| `\newtheorem{Theorem}{Theorem}[section]` | `parent_counter: section` for all, or `parent_counter: {Theorem: section}` |
| `\swapnumbers` | `swapnumbers: true` |
| `\renewcommand{\proofname}{Beweis}` | `name_to_text: {proof: Beweis}` |
| `\renewcommand{\qedsymbol}{$\blacksquare$}` | `qed_symbol: $\blacksquare$` |
| `\newtheoremstyle` | `styles`: see [Styles](index.md#styles) |

# Theorems

```latex
\begin{Theorem}[Euler]\label{thm:euler}
For real $x$, $e^{ix} = \cos x + i \sin x$.
\end{Theorem}

\begin{Lemma}\label{lem:nz}
$e^z \neq 0$ for every complex $z$.
\end{Lemma}
```

The environment is the class, the label is the id, and the note is a
span with the class `info`:

```markdown
::: {#thm:euler .Theorem}
[Euler]{.info} For real $x$, $e^{ix} = \cos x + i \sin x$.
:::

::: {#lem:nz .Lemma}
$e^z \neq 0$ for every complex $z$.
:::
```

With no label the class alone will do, `::: Theorem`. A name with a space
in it has an underscore as a class: `::: Main_Theorem`.

# Proofs

```latex
\begin{proof}
Compare the series.
\end{proof}

\begin{proof}[Another proof]
Differentiate:
\[f'(x) = 0. \qedhere\]
\end{proof}
```

`proof` needs no declaring:

```markdown
::: proof
Compare the series.
:::

::: proof
[Another proof]{.info} Differentiate:
$$f'(x) = 0. \qedhere$$
:::
```

# References

A reference is written as a citation of the label. `@` is the name and the
number, brackets are parentheses, and `-` leaves the name out:

| LaTeX | Markdown | Gives |
| ----- | -------- | ----- |
| `Theorem~\ref{thm:euler}`, `\Cref{thm:euler}` | `@thm:euler` | Theorem 1 |
| `(Theorem~\ref{thm:euler})` | `[@thm:euler]` | (Theorem 1) |
| `(see Theorem~\ref{thm:euler}, above)` | `[see @thm:euler, above]` | (see Theorem 1, above) |
| `(Theorem~\ref{thm:euler}; Lemma~\ref{lem:nz})` | `[@thm:euler; @lem:nz]` | (Theorem 1; Lemma 2) |
| `Results~\ref{thm:euler} and~\ref{lem:nz}` | `Results [-@thm:euler] and [-@lem:nz]` | Results 1 and 2 |
| `\ref{lem:nz}` | `\ref{lem:nz}` | 2 |
| `\eqref{lem:nz}` | `\eqref{lem:nz}` | (2) |

The name is the one that was declared, whatever the label says. `@knuth`
and `[@knuth]`, of a bibliography, are `\textcite` and `\parencite`, and
are pandoc's, not this filter's.
