#!/usr/bin/env bash
# Runs the real scripts out of promote.yml and image.yml against a fake registry.
# Needs Linux, or any bash 4+, with git, jq and yq.
here=$(cd "$(dirname "$0")" && pwd); S=$(mktemp -d); flows=$here/../.github/workflows
yq -r '.jobs.promote.steps[] | select(.name == "Promote") | .run' "$flows/promote.yml" > "$S/run.sh"
yq -r '.jobs.build.steps[] | select(.id == "name") | .run' "$flows/image.yml" > "$S/ver.sh"
[[ -s $S/run.sh && -s $S/ver.sh ]] || { echo "Could not read the scripts"; exit 1; }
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
wait
[[ ! -e $S/failed ]]
