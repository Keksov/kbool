# docs/dev — development history

Plans, ledgers, reviews and coverage notes: how kbool was built, kept as
history. None of it is needed to use the toolkit; the user documentation lives
in the READMEs and the `docs/` of each unit.

Each repo keeps its own history under its own `docs/dev/`:

| repo | live, under `docs/dev/` | closed, under `docs/dev/archive/` |
|---|---|---|
| `kcl/` | `REVIEW.md`, `review-2026-09-06/` (the review reports and their repro scripts); `fv/` (`PLAN.md`, `P3_DESIGN.md`, `P4_DESIGN.md`, `fv_ledger.json`); `fpjson/` (`PLAN.md`, `fpjson_ledger.json`); per unit `<unit>/TEST_COVERAGE_NOTES.md` | `PLAN.md`, `kcl_ledger.json`; per finished unit `<unit>/PLAN.md`, `<unit>/<unit>_ledger.json`; `fv/P2_DESIGN.md`, `fv/fv_ledger.json` (the closed fv phases and stages) |
| `kklass/` | `OPTIMIZATION.md`, `image_ledger.json` (decisions, targets, the open list) | `PLAN.md`, `USES_PLAN.md`, `PERF_PLAN.md`, `IMAGE_PLAN.md`, `kklass_ledger.json`, `uses_ledger.json`, `perf_ledger.json`, `image_ledger.json` (the closed stages) |
| `ktests/` | — | `PLAN.md`, `GATE_PLAN.md`, `ktests_ledger.json`, `gate_ledger.json` |
| root | `LAUNCH_PLAN.md`, `LAUNCH_TASKS.md`, `launch_ledger.json`, `PORTING.md`, `launch/` | `OPTIMIZATION_PLAN.md`, `optimization_ledger.json`, `LAUNCH_TASKS.md` (cards L0–L2), `launch_ledger.json` (the closed tasks) |

The rule: `<repo>/<dir>/<file>` lives at `<repo>/docs/dev/<dir>/<file>`.

## Archive rule

A closed plan or ledger moves to the archive: `<repo>/docs/dev/<path>` goes
to `<repo>/docs/dev/archive/<path>` with the same file name. Only the live
work stays at `docs/dev/`, so a session that reads it does not also read the
whole history.

- **A plan or ledger is closed** when every phase is done and nothing in it
  is still open. The plan and its ledger move together (`git mv`), in the same
  commit that closes them.
- **A live ledger with closed phases** keeps only what is still open. The
  closed phases, stages or tasks move, verbatim, into a file of the same name
  under `archive/` (`archived_from`, `archived`, `note`, then the moved
  sections). The live ledger gets an `archive` key that names the file and
  lists what moved, and a phase that stays keeps the ids of its moved stages
  under `archived_stages`. When the last open item closes, what remains is
  merged into the archive file and the live file is removed.
- **Open items are never archived.** An open finding, a deferred stage or an
  owner question stays in a live ledger. If its ledger closes, the item first
  moves to the ledger of the work that takes it over.
- **Links follow the move.** Rewrite `docs/dev/<path>` to
  `docs/dev/archive/<path>` everywhere outside the archive. Then run
  `bash tools/porting/mdlinks.sh` and fix every relative link the move broke,
  in the archived files and in the files that point at them. Code comments
  that cite `<repo>/<dir>/PLAN.md §N` keep working: search for the file name
  under `docs/dev/` and `docs/dev/archive/`.

In this repo (the root):

- [SESSION_COPIES.md](SESSION_COPIES.md) — a copy of the repositories for each work
  session: the script, the order of work, the rules.
- [PORTING.md](PORTING.md) — the portability analysis (other platforms).
- [launch/](launch/) — the analysis behind the public launch (inventories,
  triage tables, probes).
- [archive/](archive/) — the closed plans and ledgers of the root repo.

These files are a record, not a promise: paths and numbers in them are as of
the day they were written.
