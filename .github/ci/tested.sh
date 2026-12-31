#!/bin/sh
# .github/ci/tested.sh -- has the whole gate passed on this very commit already?
# (POSIX sh, needs gh and jq; ci.yml's job `rows`, on a push to main only.) Prints the
# address of the run to rely on, or nothing: then the push tests everything. Always rc 0;
# stderr says why. When in doubt, nothing: a needless test costs two hours, a missing one
# lets a broken commit look green.
#
# The run must be ci.yml's, of this repository, started by hand on this commit (head_sha),
# finished and successful, and it must be a WHOLE gate. That is read from its jobs, not
# from its event or title (a PARTIAL run is started by hand too): each row of rows.sh and
# `shellcheck` there exactly once and successful, under its plain name (a partial run's
# rows are called `... PARTIAL`), and nothing else but `rows` and a skipped `parts`.
# A pull request's run does not count: it tests a merge, not its head_sha.
#
#   GITHUB_REPOSITORY  owner/name          GITHUB_SHA  the commit
#   GH_TOKEN           for gh; reading the runs of a public repository takes no `actions`
#                      right. Do not ask for one in ci.yml: the submodules' ci.yml call that
#                      file with `contents: read` alone, and a called workflow may not have
#                      more than its caller.
#
#     GITHUB_REPOSITORY=Keksov/kbool GITHUB_SHA=$(git rev-parse HEAD) sh .github/ci/tested.sh
set -uf

repo=${GITHUB_REPOSITORY:-}
sha=${GITHUB_SHA:-}
here=$(dirname "$0")

no() { echo "tested.sh: $*" >&2; exit 0; }

# api PATH: the answer, or rc 1; a slow GitHub must not end the job `rows`
api() { timeout 30 gh api -H 'Accept: application/vnd.github+json' "repos/$repo/$1"; }

[ -n "$repo" ] || no 'no GITHUB_REPOSITORY'
case $sha in
    '' | *[!0-9a-f]*) no "not a commit: '$sha'" ;;
esac
[ "${#sha}" -eq 40 ] || no "not a commit: '$sha'"

# the job names of a whole gate, as JSON: ["linux (debian 13)", ..., "shellcheck"]
rows=$(GATE_ROWS='' GATE_SUITES='' sh "$here/rows.sh") || no 'rows.sh failed'
# shellcheck disable=SC2016 # jq's variables
want=$(printf '%s\n' "$rows" | jq -Rnc '
    [inputs | select(test("^(linux|macos|freebsd|windows)=")) | capture("^(?<p>[a-z]+)=(?<j>.*)$")
     | .p as $p | .j | fromjson[] | "\($p) (\(.name))"] + ["shellcheck"]') || no 'the row names cannot be read'
n=$(printf '%s\n' "$want" | jq 'length') || no 'the row names cannot be read'
[ "$n" -ge 10 ] || no "only $n job names"

runs=$(api "actions/workflows/ci.yml/runs?head_sha=$sha&event=workflow_dispatch&status=success&per_page=20") ||
    no 'GitHub does not list the runs'
# shellcheck disable=SC2016
ids=$(printf '%s\n' "$runs" | jq -r --arg sha "$sha" --arg repo "$repo" '
    [.workflow_runs[]
    | select(.head_sha == $sha and .event == "workflow_dispatch" and .status == "completed"
        and .conclusion == "success" and .path == ".github/workflows/ci.yml"
        and .repository.full_name == $repo and .head_repository.full_name == $repo)
    | .id | select(type == "number") | tostring] | join(" ")') || no 'the list of runs cannot be read'
[ -n "$ids" ] || no "no finished successful run by hand on $sha"

tried=0
for id in $ids; do
    tried=$((tried + 1))
    [ "$tried" -le 4 ] || no 'more runs than it is worth to ask for'
    jobs=$(api "actions/runs/$id/jobs?filter=latest&per_page=100") || { echo "tested.sh: run $id: no list of jobs" >&2; continue; }
    # shellcheck disable=SC2016
    why=$(printf '%s\n' "$jobs" | jq -r --arg sha "$sha" --argjson want "$want" --argjson id "$id" '
        .jobs as $j
        | ($j | map(.name)) as $names
        | if ($j | length) == 0 or .total_count != ($j | length) then "not every job is listed"
          elif any($j[]; .run_id != $id or .head_sha != $sha) then "jobs of another run or commit"
          elif ($want - $names) != [] then "not a whole gate, without: \($want - $names | join("; "))"
          elif ($names - $want - ["rows", "parts"]) != [] then "unknown jobs: \($names - $want - ["rows", "parts"] | join("; "))"
          elif ($names | unique | length) != ($names | length) then "a job is there twice"
          elif any($j[]; .status != "completed" or (.conclusion != "success" and (.name != "parts" or .conclusion != "skipped")))
              then "a job is not successful"
          else "whole" end') || why='the list of jobs cannot be read'
    if [ "$why" = whole ]; then
        echo "tested.sh: run $id: the whole gate, green, on $sha" >&2
        printf 'https://github.com/%s/actions/runs/%s\n' "$repo" "$id"
        exit 0
    fi
    echo "tested.sh: run $id: ${why:-the list of jobs cannot be read}" >&2
done
no "no whole green gate on $sha"
