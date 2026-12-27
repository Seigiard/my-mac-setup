# Proportion check

Reached from step 3 of `research`, step 4 of `code-review`, `shape.md` and `spec.md` in `platform-layer/`, and the revmux `simplify` lens.

A solution is in **proportion** when its size matches the problem it removes. The check runs before the work is built, while a cut is still free. It ends in one line, or in one question to the person.

## The check

Answer three things from the evidence in hand:

1. **The heavy part.** The one element of the solution that carries most of its size: most of the open questions, of the contracts, of the files, or of the migration.
2. **The cut.** The solution without the heavy part, or with its simplest form: a fixed value, a manual step, one case in place of every case. State the share of the problem the cut still removes, and who it leaves out.
3. **The floor.** The smallest change that removes the measured impact.

The solution is out of proportion when the cut removes most of the problem, or when the heavy part serves a case that nobody reported or measured.

## Two signals

Each signal starts the check at once, wherever the work stands:

- **Cluster.** Three or more open questions concern one element. Those questions are the price of that element, and the element is the heavy part.
- **Growth.** The solution holds an element that the problem statement does not name.

## The result

- **In proportion:** one line that names the heavy part and why the problem needs it. Then go on.
- **Out of proportion:** one question to the person: is the heavy part worth its size? Give the cut as the answer you would pick, with what it loses. This question replaces the detail questions about the heavy part: they wait for its answer, and the cut may remove them.
