---
title: Cross-references
amsthm:
  plain:
    - Theorem:
        - Lemma
---

Give an environment an identifier, and cite it. A reference can come
before what it refers to, as @nz does here.

::: {#euler .Theorem}
[Euler]{.info} $e^{i\pi} + 1 = 0$.
:::

::: {#nz .Lemma}
$e^z \neq 0$ for every complex $z$.
:::

| You write                | You get                | LaTeX gets                               |
| ------------------------ | ---------------------- | ---------------------------------------- |
| `@euler`                 | @euler                 | `Theorem~\ref{euler}`                    |
| `[@euler]`               | [@euler]               | `(Theorem~\ref{euler})`                  |
| `[-@euler]`              | [-@euler]              | `\ref{euler}`                            |
| `[see @euler, above]`    | [see @euler, above]    | `(see Theorem~\ref{euler}, above)`       |
| `[@euler; @nz]`          | [@euler; @nz]          | `(Theorem~\ref{euler}; Lemma~\ref{nz})`  |
| `Results [-@euler; -@nz]`| Results [-@euler; -@nz]| `Results \ref{euler}, \ref{nz}`          |
| `\ref{nz}`               | \ref{nz}               | `\ref{nz}`                               |
| `\eqref{nz}`             | \eqref{nz}             | `\eqref{nz}`                             |

A reference reads as a citation of a paper does: `@` is the name in the
sentence, brackets are parentheses, and `-` leaves the name out. The
name stays right if Lemma later becomes Proposition.

In the italic body of a theorem a reference is italic, as in LaTeX, and
the number from `\eqref` upright:

::: Theorem
By @nz and \eqref{euler}, the exponential has no zeros.
:::
