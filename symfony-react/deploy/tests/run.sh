#!/usr/bin/env bash
# The tests of deploy, on throwaway repositories (a bare origin, a clone, a worktree) and
# a fake clever that answers from files the tests write. Nothing leaves the temporary
# folder. About twenty seconds.
#
#   symfony-react/deploy/tests/run.sh

set -u

DEPLOY=$(cd "$(dirname "$0")/.." && pwd)/deploy
TMP=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT

export GIT_CONFIG_GLOBAL=$TMP/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name Test
git config --global user.email test@example.invalid
git config --global init.defaultBranch main
export DEPLOY_POLL_INTERVAL=1

# The fake clever.
# - `activity --app <id> --format json`: for each app, the state file says what the
#   deployment of its branch's tip looks like (none, WIP, OK, FAIL, error), dated at the
#   first call; a fixed file, when present, is printed as is. Each app logged in calls.
# - `restart --app <id> --commit <sha>`: logged in restarts; when an on-restart file gives
#   a state, a new deployment of the tip in that state follows the first one.
# - `logs --app <id> --deployment-id <id> …`: logged in logs-asked, prints the log file.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/clever" << 'EOF'
#!/usr/bin/env bash
cmd=$1
shift
while [ $# -gt 0 ]; do
    case "$1" in
        --app) app=$2; shift ;;
        --commit) wanted=$2; shift ;;
        --deployment-id) deployment=$2; shift ;;
    esac
    shift
done
case "$cmd" in
    restart)
        echo "$app $wanted" >> "$FAKE/restarts"
        [ -f "$FAKE/on-restart-$app" ] && echo "$(($(date +%s) + 1)) $(cat "$FAKE/on-restart-$app")" >> "$FAKE/later-$app"
        exit 0
        ;;
    logs)
        echo "$deployment" >> "$FAKE/logs-asked"
        cat "$FAKE/log-$app" 2> /dev/null
        exit 0
        ;;
esac
echo "$app" >> "$FAKE/calls"
[ -f "$FAKE/fixed-$app" ] && { cat "$FAKE/fixed-$app"; exit 0; }
state=$(cat "$FAKE/state-$app" 2> /dev/null || echo none)
[ "$state" = error ] && { echo "not logged in" >&2; exit 1; }
branch=main; [ "$app" = app_preprod ] && branch=preprod
commit=$(git -C "$FAKE/origin.git" rev-parse "$branch")
[ -f "$FAKE/date-$app" ] || date +%s > "$FAKE/date-$app"
{
    [ "$state" = none ] || echo "$(cat "$FAKE/date-$app") $state"
    cat "$FAKE/later-$app" 2> /dev/null
} | {
    n=0 sep=
    printf '['
    while read -r date state; do
        n=$((n + 1))
        printf '%s{"uuid":"deployment_%s","date":%s000,"state":"%s","action":"DEPLOY","commit":"%s","cause":"github"}' "$sep" "$n" "$date" "$state" "$commit"
        sep=,
    done
    printf ']\n'
}
EOF
chmod +x "$TMP/bin/clever"

# The fake keychain: the token of an org, when the test wrote one.
cat > "$TMP/bin/security" << 'EOF'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do [ "$1" = -a ] && account=$2; shift; done
cat "$FAKE/token-$account" 2> /dev/null || exit 44
EOF
# The fake curl: logs the method, the URL, whether the header carried the token and the
# body, then answers the next code of the codes file (201 when none is left).
cat > "$TMP/bin/curl" << 'EOF'
#!/usr/bin/env bash
method=GET
while [ $# -gt 0 ]; do
    case "$1" in
        -X) method=$2; shift ;;
        --data) data=$2; shift ;;
        http*) url=$1 ;;
    esac
    shift
done
header=$(cat)
case "$header" in *"Bearer $(cat "$FAKE"/token-* 2> /dev/null)"*) auth=token ;; *) auth=none ;; esac
echo "$method $url $auth $data" >> "$FAKE/sentry-calls"
code=201
if [ -s "$FAKE/codes" ]; then code=$(head -1 "$FAKE/codes"); tail -n +2 "$FAKE/codes" > "$FAKE/codes.next"; mv "$FAKE/codes.next" "$FAKE/codes"; fi
printf '%s' "$code"
EOF
chmod +x "$TMP/bin/clever" "$TMP/bin/security" "$TMP/bin/curl"
export PATH=$TMP/bin:$PATH

failures=0
ok() { echo "ok   $1"; }
ko() { echo "FAIL $1"; failures=$((failures + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 : attendu « $3 », obtenu « $2 »"; fi; }
contains() { case "$2" in *"$3"*) ok "$1" ;; *) ko "$1 : « $3 » absent de la sortie"; echo "$2" | sed 's/^/     /' ;; esac; }

# A fresh origin with main and preprod, a clone on a feature branch one commit ahead.
fresh() {
    export FAKE=$TMP/case$((++CASE))
    mkdir -p "$FAKE"
    git init -q --bare "$FAKE/origin.git"
    git clone -q "$FAKE/origin.git" "$FAKE/project" 2> /dev/null
    cd "$FAKE/project" || exit 2
    cat > .clever.json << 'EOF'
{"apps": [
  {"app_id": "app_prod", "alias": "PROD-site"},
  {"app_id": "app_preprod", "alias": "preprod-site"}
]}
EOF
    printf 'var/\n' > .gitignore
    git add . && git commit -qm init && git push -q origin main 2> /dev/null
    git push -q origin main:preprod 2> /dev/null
    git checkout -qb feature
    echo change > change.txt && git add change.txt && git commit -qm change
}
CASE=0
origin_main() { git -C "$FAKE/origin.git" rev-parse main; }

# --- Refusals before any push -----------------------------------------------------------

fresh
git checkout -q main
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
check 'sur main, refusé' $code 2
git checkout -q feature

echo dirty >> change.txt
before=$(origin_main)
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
check 'des changements non commités, refusé' $code 2
check '  et rien n'"'"'est poussé' "$(origin_main)" "$before"
git checkout -q change.txt

git clone -q "$FAKE/origin.git" "$FAKE/other" 2> /dev/null
(cd "$FAKE/other" && echo other > other.txt && git add other.txt && git commit -qm "commit d'ailleurs" && git push -q origin main 2> /dev/null)
before=$(origin_main)
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
check 'origin/main en avance sur la branche, refusé' $code 2
contains '  et le commit absent est nommé' "$out" "commit d'ailleurs"
check '  et rien n'"'"'est poussé' "$(origin_main)" "$before"

# --- The deployment followed to its verdict ---------------------------------------------

fresh
echo OK > "$FAKE/state-app_prod"
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
check 'déploiement OK, code 0' $code 0
check '  main porte la branche' "$(origin_main)" "$(git rev-parse HEAD)"
check "  l'application suivie est celle dont l'alias commence par prod, sans casse" "$(sort -u "$FAKE/calls")" app_prod
contains '  le rappel Sentry est donné' "$out" 'Sentry'

fresh
echo FAIL > "$FAKE/state-app_prod"
"$DEPLOY" --timeout 10 > /dev/null 2>&1
check 'déploiement en échec, code 1' $? 1

fresh
echo WIP > "$FAKE/state-app_prod"
"$DEPLOY" --start-timeout 1 --timeout 3 > /dev/null 2>&1
check 'pas de verdict dans le délai, code 3' $? 3
check '  un déploiement en cours n’est pas relancé' "$([ -f "$FAKE/restarts" ] && echo relancé || echo aucune)" aucune

fresh
printf '[{"date":%s000,"state":"OK","action":"DEPLOY","commit":"%s"}]\n' $(($(date +%s) - 3600)) "$(git rev-parse HEAD)" > "$FAKE/fixed-app_prod"
"$DEPLOY" --timeout 2 > /dev/null 2>&1
check "un déploiement de ce commit antérieur au push ne compte pas" $? 3

fresh
echo error > "$FAKE/state-app_prod"
out=$("$DEPLOY" --timeout 30 2>&1); code=$?
check 'clever en erreur trois fois, code 3 sans attendre le délai' $code 3
contains '  et il le dit' "$out" 'clever login'

# --- One relaunch at most: a deployment that never started, a download that failed ------

fresh
echo OK > "$FAKE/on-restart-app_prod"
out=$("$DEPLOY" --start-timeout 2 --timeout 15 2>&1); code=$?
check 'aucun déploiement ne démarre, relancé une fois puis OK, code 0' $code 0
check '  clever restart porte le commit poussé' "$(cat "$FAKE/restarts")" "app_prod $(git rev-parse HEAD)"
contains '  et il le dit' "$out" 'relancé une fois'

fresh
out=$("$DEPLOY" --start-timeout 1 --timeout 4 2>&1); code=$?
check 'toujours rien après la relance : code 3' $code 3
check '  une seule relance' "$(wc -l < "$FAKE/restarts" | tr -d ' ')" 1

TRANSIENT_LOG='2026-10-29T12:48:05.263Z:   - Downloading vendor/package (v1.0.0)
2026-10-29T12:48:20.535Z:     Failed to download vendor/archive from dist: The "https://codeload.github.com/vendor/archive/legacy.zip/2a45" file could not be downloaded (HTTP/2 429 )
2026-10-29T12:48:20.677Z: [ERROR] Error during build, please review the log and check your application accordingly: composer.phar install failed'

fresh
echo FAIL > "$FAKE/state-app_prod"
echo OK > "$FAKE/on-restart-app_prod"
printf '%s\n' "$TRANSIENT_LOG" > "$FAKE/log-app_prod"
out=$("$DEPLOY" --timeout 15 2>&1); code=$?
check 'échec sur un 429, relancé une fois puis OK, code 0' $code 0
check '  le journal lu est celui du déploiement en échec' "$(cat "$FAKE/logs-asked")" deployment_1
contains '  ses dernières lignes sont affichées' "$out" 'could not be downloaded (HTTP/2 429 )'
check '  clever restart porte le commit en échec' "$(cat "$FAKE/restarts")" "app_prod $(git rev-parse HEAD)"

fresh
echo FAIL > "$FAKE/state-app_prod"
echo FAIL > "$FAKE/on-restart-app_prod"
printf '%s\n' "$TRANSIENT_LOG" > "$FAKE/log-app_prod"
"$DEPLOY" --timeout 15 > /dev/null 2>&1
check 'échec sur un 429, relancé, échec encore : code 1' $? 1
check '  une seule relance' "$(wc -l < "$FAKE/restarts" | tr -d ' ')" 1

fresh
echo FAIL > "$FAKE/state-app_prod"
echo OK > "$FAKE/on-restart-app_prod"
printf '%s\n' '2026-10-29T12:48:20.600Z: Script cache:clear returned with error code 255' \
    '2026-10-29T12:48:20.677Z: [ERROR] Deploy failed in 0 minutes and 28 seconds.' > "$FAKE/log-app_prod"
out=$("$DEPLOY" --timeout 15 2>&1); code=$?
check 'échec qui n’est pas un téléchargement, code 1' $code 1
check '  sans relance' "$([ -f "$FAKE/restarts" ] && echo relancé || echo aucune)" aucune
contains '  ses dernières lignes sont affichées' "$out" 'cache:clear returned with error code 255'

fresh
echo FAIL > "$FAKE/on-restart-app_prod"
printf '%s\n' "$TRANSIENT_LOG" > "$FAKE/log-app_prod"
"$DEPLOY" --start-timeout 1 --timeout 15 > /dev/null 2>&1
check 'relancé faute de démarrage, puis échec sur un 429 : code 1' $? 1
check '  une seule relance dans la même exécution' "$(wc -l < "$FAKE/restarts" | tr -d ' ')" 1

fresh
printf '[{"date":%s000,"state":"OK","action":"DEPLOY","commit":"%s"}]\n' "$(date +%s)" "$(git rev-parse HEAD)" > "$FAKE/fixed-app_preprod"
mkdir -p sub && cd sub
"$DEPLOY" --app preprod-site --timeout 10 > /dev/null 2>&1
check "--app choisit l'application par son alias, lancé depuis un sous-dossier" "$?:$(sort -u "$FAKE/calls")" 0:app_preprod
cd ..

# --- preprod brought back in line ------------------------------------------------------

fresh
echo OK > "$FAKE/state-app_prod"
echo OK > "$FAKE/state-app_preprod"
# preprod holds the feature through a merge, as /preprod leaves it.
git clone -q -b preprod "$FAKE/origin.git" "$FAKE/pp" 2> /dev/null
git push -q origin feature 2> /dev/null
(cd "$FAKE/pp" && git fetch -q origin feature && git merge -q --no-ff -m "Merge feature into preprod" FETCH_HEAD && git push -q origin preprod 2> /dev/null)
old_preprod=$(git -C "$FAKE/origin.git" rev-parse preprod)
out=$("$DEPLOY" --preprod --timeout 10 2>&1); code=$?
check 'preprod sans rien d’unique, alignée, code 0' $code 0
check '  son contenu est celui de main' "$(git -C "$FAKE/origin.git" rev-parse preprod^{tree})" "$(git -C "$FAKE/origin.git" rev-parse main^{tree})"
git -C "$FAKE/origin.git" merge-base --is-ancestor "$old_preprod" preprod
check '  sans forcer : l’ancienne preprod reste dans son historique' $? 0

fresh
echo OK > "$FAKE/state-app_prod"
git clone -q -b preprod "$FAKE/origin.git" "$FAKE/pp" 2> /dev/null
(cd "$FAKE/pp" && echo test > recette.txt && git add recette.txt && git commit -qm "recette en cours" && git push -q origin preprod 2> /dev/null)
old_preprod=$(git -C "$FAKE/origin.git" rev-parse preprod)
echo OK > "$FAKE/state-app_preprod"
out=$("$DEPLOY" --preprod --timeout 10 2>&1); code=$?
check 'preprod porte un commit unique : main fusionnée à côté, code 0' $code 0
contains '  le commit gardé est nommé' "$out" 'recette en cours'
git -C "$FAKE/origin.git" merge-base --is-ancestor "$old_preprod" preprod
check '  sans forcer : la recette reste dans preprod' $? 0
git -C "$FAKE/origin.git" merge-base --is-ancestor main preprod
check '  preprod porte main' $? 0
check '  main est bien déployée' "$(origin_main)" "$(git rev-parse HEAD)"
check "  l'application preprod est suivie" "$(grep -c app_preprod "$FAKE/calls")" 1

# main conflicts with what preprod tests: preprod is left as it is, the files named.
fresh
echo OK > "$FAKE/state-app_prod"
git clone -q -b preprod "$FAKE/origin.git" "$FAKE/pp" 2> /dev/null
(cd "$FAKE/pp" && echo recette > change.txt && git add change.txt && git commit -qm "recette en conflit" && git push -q origin preprod 2> /dev/null)
old_preprod=$(git -C "$FAKE/origin.git" rev-parse preprod)
out=$("$DEPLOY" --preprod --timeout 10 2>&1); code=$?
check 'main en conflit avec la recette de preprod : déployé mais code 4' $code 4
contains '  le fichier en conflit est nommé' "$out" '  change.txt'
check '  preprod est intacte' "$(git -C "$FAKE/origin.git" rev-parse preprod)" "$old_preprod"
check '  main est bien déployée' "$(origin_main)" "$(git rev-parse HEAD)"

# Seen December 2026: a branch in UAT, rebased (other hashes) and finished on main
# by one more commit, while preprod tests something else. The next branch cut from main then merges
# into preprod without conflicting with the UAT copy of the finished change.
fresh
echo OK > "$FAKE/state-app_prod"
echo OK > "$FAKE/state-app_preprod"
git clone -q -b preprod "$FAKE/origin.git" "$FAKE/pp" 2> /dev/null
(cd "$FAKE/pp" && echo test > recette.txt && git add recette.txt && git commit -qm "recette d'un autre" && git push -q origin preprod 2> /dev/null)
git push -q origin feature 2> /dev/null
(cd "$FAKE/pp" && git fetch -q origin feature && git merge -q --no-ff -m "Merge feature into preprod" FETCH_HEAD && git push -q origin preprod 2> /dev/null)
git clone -q "$FAKE/origin.git" "$FAKE/other" 2> /dev/null
(cd "$FAKE/other" && echo autre > autre.txt && git add autre.txt && git commit -qm autre && git push -q origin main 2> /dev/null)
git fetch -q origin && git rebase -q origin/main
echo "change, fini" > change.txt && git commit -qam "fin de la fonctionnalité"
"$DEPLOY" --preprod --timeout 10 > /dev/null 2>&1
check 'fonctionnalité finie sur main après sa recette, preprod reçoit main, code 0' $? 0
rm -f "$FAKE"/date-*
git fetch -q origin && git checkout -qb suivante origin/main && echo suivante > suivante.txt && git add suivante.txt && git commit -qm suivante
out=$("$DEPLOY" --uat --alongside --timeout 10 2>&1); code=$?
check '  la branche suivante part en recette sans conflit, code 0' $code 0
check '  preprod a la version finale' "$(git -C "$FAKE/origin.git" show preprod:change.txt)" "change, fini"

# A branch in UAT, then rebased before its deploy: preprod holds the same patch under two
# hashes, the one of the UAT and main's, which preprod also holds once aligned.
fresh
echo OK > "$FAKE/state-app_prod"
echo OK > "$FAKE/state-app_preprod"
git clone -q -b preprod "$FAKE/origin.git" "$FAKE/pp" 2> /dev/null
git push -q origin feature 2> /dev/null
(cd "$FAKE/pp" && git fetch -q origin feature && git merge -q --no-ff -m "Merge feature into preprod" FETCH_HEAD && git push -q origin preprod 2> /dev/null)
git clone -q "$FAKE/origin.git" "$FAKE/other" 2> /dev/null
(cd "$FAKE/other" && echo autre > autre.txt && git add autre.txt && git commit -qm autre && git push -q origin main 2> /dev/null)
git fetch -q origin && git rebase -q origin/main
"$DEPLOY" --preprod --timeout 10 > /dev/null 2>&1
check 'branche rebasée après sa recette, déployée, preprod alignée, code 0' $? 0
rm -f "$FAKE"/date-*
# The next change edits the same lines: the UAT commit no longer replays cleanly on main.
git checkout -qb suite && echo suite > change.txt && git add change.txt && git commit -qm suite
out=$("$DEPLOY" --uat --timeout 10 2>&1)
case "$out" in
    *'porte aussi'*) ko "  --uat ensuite : le patch déjà en main n'est pas listé"; echo "$out" | sed 's/^/     /' ;;
    *) ok "  --uat ensuite : le patch déjà en main n'est pas listé" ;;
esac
rm -f "$FAKE"/date-*
out=$("$DEPLOY" --preprod --timeout 10 2>&1); code=$?
check '  le déploiement suivant aligne preprod, code 0' $code 0
check '  son contenu est celui de main' "$(git -C "$FAKE/origin.git" rev-parse preprod^{tree})" "$(git -C "$FAKE/origin.git" rev-parse main^{tree})"

# --- --uat: the branch merged into preprod, main untouched -------------------------------

fresh
echo OK > "$FAKE/state-app_preprod"
git clone -q -b preprod "$FAKE/origin.git" "$FAKE/pp" 2> /dev/null
(cd "$FAKE/pp" && echo test > recette.txt && git add recette.txt && git commit -qm "recette d'un autre" && git push -q origin preprod 2> /dev/null)
old_preprod=$(git -C "$FAKE/origin.git" rev-parse preprod)
before=$(origin_main)
out=$("$DEPLOY" --uat --timeout 10 2>&1); code=$?
check '--uat : preprod porte un commit absent de main, arrêté sans fusionner, code 4' $code 4
contains '  le commit est nommé' "$out" "recette d'un autre"
check '  preprod est intacte' "$(git -C "$FAKE/origin.git" rev-parse preprod)" "$old_preprod"
check "  aucun déploiement n'est suivi" "$(cat "$FAKE/calls" 2> /dev/null)" ''
out=$("$DEPLOY" --uat --alongside --timeout 10 2>&1); code=$?
check '--uat --alongside : fusionnée dans preprod et déployée, code 0' $code 0
git -C "$FAKE/origin.git" merge-base --is-ancestor "$(git rev-parse HEAD)" preprod
check '  preprod porte la branche' $? 0
git -C "$FAKE/origin.git" merge-base --is-ancestor "$old_preprod" preprod
check '  sans forcer : ce que preprod portait reste' $? 0
check '  main est intacte' "$(origin_main)" "$before"
check '  la branche est poussée' "$(git -C "$FAKE/origin.git" rev-parse feature)" "$(git rev-parse HEAD)"
check "  l'application suivie est preprod" "$(sort -u "$FAKE/calls")" app_preprod
contains '  ce que preprod porte d’autre est nommé' "$out" "recette d'un autre"
check '  on reste sur la branche' "$(git branch --show-current)" feature

fresh
echo OK > "$FAKE/on-restart-app_preprod"
out=$("$DEPLOY" --uat --start-timeout 2 --timeout 15 2>&1); code=$?
check '--uat : aucun déploiement ne démarre, relancé une fois puis OK, code 0' $code 0
check '  clever restart porte le commit de preprod' "$(cat "$FAKE/restarts")" "app_preprod $(git -C "$FAKE/origin.git" rev-parse preprod)"

fresh
git clone -q -b preprod "$FAKE/origin.git" "$FAKE/pp" 2> /dev/null
(cd "$FAKE/pp" && echo autre > change.txt && git add change.txt && git commit -qm conflit && git push -q origin preprod 2> /dev/null)
old_preprod=$(git -C "$FAKE/origin.git" rev-parse preprod)
out=$("$DEPLOY" --uat --alongside --timeout 10 2>&1); code=$?
check '--uat : conflit avec preprod, refusé, code 2' $code 2
contains '  le fichier en conflit est nommé' "$out" 'change.txt'
check '  preprod est intacte' "$(git -C "$FAKE/origin.git" rev-parse preprod)" "$old_preprod"

fresh
"$DEPLOY" --uat --preprod --timeout 10 > /dev/null 2>&1
check '--uat avec --preprod, refusé, code 2' $? 2
"$DEPLOY" --alongside --timeout 10 > /dev/null 2>&1
check '--alongside sans --uat, refusé, code 2' $? 2

# --- The main checkout brought up to the deployed main ---------------------------------

fresh
echo OK > "$FAKE/state-app_prod"
git checkout -q main
git worktree add -q "$FAKE/project/.claude/worktrees/lot" -b lot 2> /dev/null
cd "$FAKE/project/.claude/worktrees/lot" || exit 2
echo lot > lot.txt && git add lot.txt && git commit -qm lot
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
cd "$FAKE/project" || exit 2
check 'déployé depuis un worktree, code 0' $code 0
check '  le main du dossier principal suit le main déployé' "$(git rev-parse main)" "$(origin_main)"
contains '  et le dit' "$out" 'avancé de 1 commit'

# --- The worktree removed once deployed -------------------------------------------------

fresh
echo OK > "$FAKE/state-app_prod"
git checkout -q main
git worktree add -q "$FAKE/project/.claude/worktrees/lot" -b lot 2> /dev/null
cd "$FAKE/project/.claude/worktrees/lot" || exit 2
echo lot > lot.txt && git add lot.txt && git commit -qm lot
mkdir -p var && echo cache > var/cache.txt
out=$("$DEPLOY" --remove-worktree --timeout 10 2>&1); code=$?
cd "$FAKE/project" || exit 2
check 'worktree retiré une fois déployé, code 0' $code 0
check '  son dossier a disparu, fichiers ignorés compris' "$([ -e .claude/worktrees/lot ] && echo présent || echo absent)" absent
check '  sa branche locale aussi' "$(git branch --list lot)" ''

fresh
echo OK > "$FAKE/state-app_prod"
git checkout -q main
git worktree add -q "$FAKE/project/.claude/worktrees/lot" -b lot 2> /dev/null
cd "$FAKE/project/.claude/worktrees/lot" || exit 2
echo lot > lot.txt && git add lot.txt && git commit -qm lot && git push -q origin lot 2> /dev/null
out=$("$DEPLOY" --remove-worktree --timeout 10 2>&1); code=$?
cd "$FAKE/project" || exit 2
check 'branche poussée, retirée sur origin une fois déployée, code 0' $code 0
check '  origin ne la porte plus' "$(git -C "$FAKE/origin.git" branch --list lot)" ''

fresh
echo OK > "$FAKE/state-app_prod"
git checkout -q main
git worktree add -q "$FAKE/project/.claude/worktrees/lot" -b lot 2> /dev/null
cd "$FAKE/project/.claude/worktrees/lot" || exit 2
echo lot > lot.txt && git add lot.txt && git commit -qm lot
echo plus > plus.txt && git add plus.txt && git commit -qm plus && git push -q origin lot 2> /dev/null
git reset -q --hard HEAD~1
out=$("$DEPLOY" --remove-worktree --timeout 10 2>&1); code=$?
cd "$FAKE/project" || exit 2
check 'origin porte sur la branche un commit absent de main : gardée, code 4' $code 4
contains '  la sortie le dit' "$out" 'absents de main'
check '  origin la porte encore' "$(git -C "$FAKE/origin.git" branch --list lot | tr -d ' ')" lot

fresh
echo OK > "$FAKE/state-app_prod"
git checkout -q main
git worktree add -q "$FAKE/project/.claude/worktrees/lot" -b lot 2> /dev/null
cd "$FAKE/project/.claude/worktrees/lot" || exit 2
echo lot > lot.txt && git add lot.txt && git commit -qm lot && git push -q origin lot 2> /dev/null
git clone -q "$FAKE/origin.git" "$FAKE/other" 2> /dev/null
(cd "$FAKE/other" && echo other > other.txt && git add other.txt && git commit -qm ailleurs && git push -q origin main 2> /dev/null)
git fetch -q origin && git rebase -q origin/main
out=$("$DEPLOY" --remove-worktree --timeout 10 2>&1); code=$?
cd "$FAKE/project" || exit 2
check 'branche poussée puis rebasée avant le déploiement : main en porte le contenu, retirée sur origin, code 0' $code 0
check '  origin ne la porte plus' "$(git -C "$FAKE/origin.git" branch --list lot)" ''

fresh
echo OK > "$FAKE/state-app_prod"
out=$("$DEPLOY" --remove-worktree --timeout 10 2>&1); code=$?
check 'depuis le checkout principal, rien à retirer, code 0' $code 0
check '  la branche reste' "$(git branch --show-current)" feature

# --- The release declared to Sentry -----------------------------------------------------

sentry_project() {
    printf '[defaults]\norg = acme\nproject = site\nurl = https://de.sentry.io\n' > .sentryclirc
    git add .sentryclirc && git commit -qm sentryclirc && git push -q origin HEAD:main 2> /dev/null
    # The address GitHub gives, rewritten to the test's origin.
    git config url."$FAKE/origin.git".insteadOf git@github.com:acme/site.git
    git remote set-url origin git@github.com:acme/site.git
    git checkout -qb sentry && echo more > more.txt && git add more.txt && git commit -qm more
}

fresh
echo OK > "$FAKE/state-app_prod"
"$DEPLOY" --timeout 10 > /dev/null 2>&1
check 'sans .sentryclirc, aucun appel à Sentry' "$([ -f "$FAKE/sentry-calls" ] && echo appel || echo aucun)" aucun

fresh
echo OK > "$FAKE/state-app_prod"
sentry_project
previous=$(origin_main)
echo jeton > "$FAKE/token-acme"
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
sha=$(git rev-parse HEAD)
check 'release déclarée à Sentry, code 0' $code 0
contains '  la sortie le dit' "$out" "release prod@$sha déclarée"
first=$(sed -n 1p "$FAKE/sentry-calls")
contains "  la release va à l'organisation, sur la région, avec le jeton" "$first" "POST https://de.sentry.io/api/0/organizations/acme/releases/ token"
contains '  avec son projet et ses commits depuis le précédent' "$first" "\"projects\":[\"site\"],\"refs\":[{\"repository\":\"acme/site\",\"commit\":\"$sha\",\"previousCommit\":\"$previous\"}]"
contains '  puis son déploiement en prod' "$(sed -n 2p "$FAKE/sentry-calls")" "POST https://de.sentry.io/api/0/organizations/acme/releases/prod%40$sha/deploys/ token {\"environment\":\"prod\"}"

fresh
echo OK > "$FAKE/state-app_prod"
sentry_project
echo jeton > "$FAKE/token-acme"
printf '208\n' > "$FAKE/codes"
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
check 'release déjà créée par le SDK : ses commits posés par PUT, code 0' $code 0
contains '  le PUT suit le 208' "$(sed -n 2p "$FAKE/sentry-calls")" "PUT https://de.sentry.io/api/0/organizations/acme/releases/prod%40$(git rev-parse HEAD)/ token"

fresh
echo OK > "$FAKE/state-app_prod"
sentry_project
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
check 'sans jeton dans le trousseau, le déploiement reste un succès, code 0' $code 0
contains '  la sortie dit le jeton manquant' "$out" 'pas de jeton sentry-org-token/acme'

fresh
echo OK > "$FAKE/state-app_prod"
sentry_project
echo jeton > "$FAKE/token-acme"
printf '401\n' > "$FAKE/codes"
out=$("$DEPLOY" --timeout 10 2>&1); code=$?
check 'Sentry refuse la release : le déploiement reste un succès, code 0' $code 0
contains '  la sortie donne le code' "$out" '(HTTP 401)'

echo
if [ "$failures" -gt 0 ]; then
    echo "$failures test(s) en échec."
    exit 1
fi
echo "Tous les tests passent."
