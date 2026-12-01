# 0001. Record architecture decisions

- **Status:** accepted
- **Date:** 2026-12-01

## Context

The app makes choices that are expensive to undo: state management, the offline sync model, flavors, and what runs
natively. Six months from now, the code shows what was built but not why, or which alternatives were rejected. The
backend has the same problem, and the platform repo already keeps decision records in `docs/adr/`.

## Decision

Record each significant decision as a short Markdown file in `docs/adr/`, numbered in order (`NNNN-title.md`), using the
format in [README.md](README.md): status, context, decision, consequences.

- A decision is significant when it shapes the structure, adds a core dependency, or would take more than a day to
  reverse.
- Records are not edited after they're accepted. A changed decision gets a new record that supersedes the old one, and
  the old one's status points to it.
- Decisions that cross the API, such as the sync contract or event names, are recorded in the platform repo first, and
  this repo links to them.

## Consequences

- New contributors, and reviewers reading the repo, can follow the reasoning without asking.
- Writing a record takes a few minutes per decision. Small, reversible choices stay out of it.
- Superseded records stay in the folder, so the history is kept.
