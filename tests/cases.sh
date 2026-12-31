#!/usr/bin/env bash
# Runs the real scripts out of the workflows against a fake registry and GitHub.
# Needs Linux, or any bash 4+, with git, jq and yq.
here=$(cd "$(dirname "$0")" && pwd); S=$(mktemp -d); flows=$here/../.github/workflows
yq -r '.jobs.promote.steps[] | select(.name == "Promote") | .run' "$flows/promote.yml" > "$S/run.sh"
yq -r '.jobs.build.steps[] | select(.id == "name") | .run' "$flows/image.yml" > "$S/ver.sh"
yq -r '.jobs.merge.steps[] | select(.name == "Merge") | .run' "$flows/merge-updates.yml" > "$S/merge.sh"
[[ -s $S/run.sh && -s $S/ver.sh && -s $S/merge.sh ]] || { echo "Could not read the scripts"; exit 1; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
t(){ n=$1; exp=$2; why=$3; shift 3; ( W=$S/w_$n; mkdir -p $W/img; cd $W; git init -q r; cd r; git commit -q --allow-empty -m a; git tag v1.2.9; git commit -q --allow-empty -m b; git rev-parse HEAD > $W/rev; echo 1.3.0 > $W/ver; echo sha256:old > $W/img/1.2.9; echo sha256:old > $W/img/latest; echo sha256:new > $W/img/dev
 export W GITHUB_REPOSITORY=Own/App GITHUB_STEP_SUMMARY=$W/sum GITHUB_OUTPUT=$W/gh_out; export "$@"; [ -n "$PRE" ] && eval "$PRE"
 PATH=$here/bin:$PATH bash -e $S/run.sh > $W/out 2>&1; rc=$?; got="rc=$rc latest=$(cat $W/img/latest) tags=$(git tag | tr '\n' ',')"
 if [ "$got" = "$exp" ] && grep -q "$why" $W/out $W/sum 2>/dev/null; then echo "ok   $n"; else touch $S/failed; echo "FAIL $n: $got (wanted $exp / $why)"; tail -3 $W/out; fi ) & }
N="sha256:new"; O="sha256:old"
t release "rc=0 latest=$N tags=v1.2.9,v1.3.0," "now 1.3.0" ROLLBACK_TO=
t rerun "rc=0 latest=$N tags=v1.2.9,v1.3.0," "now 1.3.0" ROLLBACK_TO= 'PRE=git tag v1.3.0; echo sha256:new > $W/img/1.3.0'
t rollback "rc=0 latest=$O tags=v1.2.9," "now 1.2.9" ROLLBACK_TO=1.2.9 'PRE=echo sha256:new > $W/img/latest'
t rollback_bad "rc=1 latest=$O tags=v1.2.9," "look like" ROLLBACK_TO=v5
t rollback_missing "rc=1 latest=$O tags=v1.2.9," "never published" ROLLBACK_TO=0.0.9
t taken_image "rc=1 latest=$O tags=v1.2.9," "already a different image" ROLLBACK_TO= 'PRE=echo sha256:x > $W/img/1.3.0'
t taken_tag "rc=1 latest=$O tags=v1.2.9,v1.3.0," "already a different commit" ROLLBACK_TO= 'PRE=git tag v1.3.0 HEAD~1'
t registry_down "rc=1 latest=$O tags=v1.2.9," "503" ROLLBACK_TO= NETFAIL=1
t nodev "rc=1 latest=$O tags=v1.2.9," "no dev image" ROLLBACK_TO= 'PRE=rm $W/img/dev'
t norev "rc=1 latest=$O tags=v1.2.9," "which commit" ROLLBACK_TO= 'PRE=echo none > $W/rev'
t nover "rc=1 latest=$O tags=v1.2.9," "no release number" ROLLBACK_TO= 'PRE=echo a8344cd > $W/ver'
t latest_fails "rc=1 latest=$O tags=v1.2.9,v1.3.0," "boom" ROLLBACK_TO= FAILTAG=latest
v(){ ( D=$S/v_$1; mkdir -p $D/o/r; cd $D/o/r; git init -q .; git commit -q --allow-empty -m a; for x in $3; do git tag $x; done; echo "$2" > VERSION; export GITHUB_SERVER_URL=$D/o GITHUB_REPOSITORY=r GITHUB_OUTPUT=$D/out; bash -e $S/ver.sh > $D/log 2>&1; got="$? $(sed -n 's/^version=//p' $D/out 2>/dev/null)"; [ "$got" = "$4" ] && echo "ok   version_$1" || { touch $S/failed; echo "FAIL version_$1: $got (wanted $4)"; cat $D/log; } ) & }
v first 0.1.0 "" "0 0.1.0"
v ahead 1.3.0 "v1.2.9 v1.2.10" "0 1.3.0"
v released 1.2.9 "v1.2.9" "0 1.2.10"
v behind 1.0.0 "v1.9.0 v1.10.4 v1.11.0-dev latest" "0 1.10.5"
v bad v1 "" "1 "

# m NAME EXPECTED-EXIT MERGED? REASON MESSAGE [overrides]: decides about one Dependabot pull request.
m(){ ( export F=$S/m_$1; mkdir -p $F; why=$4 want="$2 $3" MSG=$5 WHO='dependabot[bot]' OWNER='dependabot[bot]' HEAD=abc FILES=web/package-lock.json N=1 OK=true; for x in "${@:6}"; do eval "$x"; done
 jq -n --arg h "$HEAD" --arg o "$OWNER" '[{state:"open",number:7,head:{sha:$h,repo:{full_name:"o/r"}},base:{ref:"main"},user:{login:$o}}]' > $F/pulls
 jq -n --arg w "$WHO" --arg m "$MSG" --argjson n $N --argjson ok $OK '[range($n)|{author:{login:$w},commit:{message:$m,verification:{verified:$ok}}}]' > $F/commits
 echo "$FILES" > $F/files; [ -n "$REFUSE" ] && echo $REFUSE > $F/refuse; [ -n "$RUNNING" ] && echo $RUNNING > $F/running; [ -n "$FLAKY" ] && seq $FLAKY > $F/flaky
 export SHA=abc BASE=main GH_REPO=o/r PUBLISH_WORKFLOW=ci.yml GITHUB_STEP_SUMMARY=$F/sum
 sleep(){ :; }; export -f sleep; PATH=$here/bin:$PATH bash -e $S/merge.sh > $F/out 2>&1; rc=$?
 [ "$(tail -1 $F/log 2>/dev/null)" = "workflow run ci.yml --ref main" ] && got="$rc yes" || got="$rc no"
 if [ "$got" = "$want" ] && grep -q "$why" $F/out; then echo "ok   merge_$1"; else touch $S/failed; echo "FAIL merge_$1: $got (wanted $want / $why)"; cat $F/out; fi ) & }
d(){ printf 'updated-dependencies:\n'; for x in "$@"; do printf -- '- dependency-name: %s\n  dependency-type: indirect\n' "${x%%=*}"; [[ $x == *=* ]] && printf '  update-type: version-update:semver-%s\n' "${x#*=}"; done; echo ...; }
one='Bump ws

Bumps [ws](https://github.com/websockets/ws) from 8.21.3 to 8.23.4.

---
'
m minor 0 yes "Merged #7" "$one$(d ws)"
m labelled 0 yes "Merged #7" "x"$'\n'"$(d ws=minor '"@types/react"=patch')"
m scoped 0 yes "Merged #7" 'Updates `@types/react` from 19.2.1 to 19.3.0'$'\n'"$(d '"@types/react"')"
m docker 0 yes "Merged #7" 'Updates `nginx` from 1.26-alpine to 1.27-alpine'$'\n'"$(d nginx)"
m python 0 no "language version" 'Updates `python` from 3.12-slim to 3.15-slim'$'\n'"$(d python)"
m go 0 no "language version" 'Updates `golang` from 1.26-alpine to 1.27-alpine'$'\n'"$(d golang)"
m major 0 no "major version" 'Bumps [ws](https://x) from 8.2.0 to 9.0.0.'$'\n'"$(d ws)"
m major_two_digits 0 no "major version" 'Updates `node` from 2-alpine to 26-alpine'$'\n'"$(d node)"
m major_among_minor 0 no "major version" "x"$'\n'"$(d ws=minor vite=major)"
m one_unknown 0 no "major version" "$one$(d ws tar)"
m removed 0 no "major version" 'Bumps [tar](https://x). It is no longer used.'$'\n'"$(d tar)"
m no_list 0 no "major version" "$one"
m not_numbered 0 no "major version" 'Updates `alpine` from edge to latest'$'\n'"$(d alpine)"
m workflow_file 0 no "changes workflows" "$one$(d ws)" 'FILES=.github/workflows/ci.yml'
m extra_commit 0 no "someone else" "$one$(d ws)" N=2
m other_author 0 no "someone else" "$one$(d ws)" WHO=mallory
m unsigned 0 no "someone else" "$one$(d ws)" OK=false
m not_dependabot 0 no "Nothing to merge" "$one$(d ws)" OWNER=mallory
m moved_on 0 no "Nothing to merge" "$one$(d ws)" HEAD=def
m publish_retried 0 yes "Merged #7" "$one$(d ws)" FLAKY=2
m publish_down 1 no "by hand" "$one$(d ws)" FLAKY=9
m conflict 0 no "will rebase" "$one$(d ws)" REFUSE=CONFLICTING
m still_testing 0 no "still being tested" "$one$(d ws)" REFUSE=MERGEABLE RUNNING=1
m refused 1 no "Could not merge" "$one$(d ws)" REFUSE=MERGEABLE
wait
[[ ! -e $S/failed ]]
