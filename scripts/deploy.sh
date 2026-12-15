#!/usr/bin/env bash
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
mode=()
if [[ $# -eq 1 && $1 == --dry-run ]]; then
    mode=(-n)
elif [[ $# -gt 0 ]]; then
    echo 'Usage: deploy.sh [--dry-run]' >&2
    exit 1
fi
[[ -f site/index.html ]] || { echo 'Missing site/index.html' >&2; exit 1; }
changes=$(git status --porcelain --untracked-files=normal)
[[ -z $changes ]] || { echo 'Uncommitted changes' >&2; exit 1; }
transport='ssh -o BatchMode=yes -o ConnectTimeout=6'
if [[ -n ${COURSE_SSH_CONFIG:-} ]]; then
    transport+=" -F \"$COURSE_SSH_CONFIG\""
fi
dest=devops:/var/www/devops-site/
rsync -avz --delete --chmod=Du=rwx,Dgo=rx,Fu=rw,Fgo=r -e "$transport" \
    ${mode[@]+"${mode[@]}"} site/ "$dest" || exit 1
[[ $# == 0 ]] || exit 0
curl --noproxy '*' -fsS --max-time 8 \
    --cacert "${COURSE_CA:-$HOME/devops.crt}" \
    https://devops.local/ -o /dev/null || exit 1
echo "Deployed $(git rev-parse --short HEAD)"
