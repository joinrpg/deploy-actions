#!/usr/bin/env bash
# Все значения приходят через env от action.yml.
set -euo pipefail

: "${REPO:?}" "${BUILT_SHA:?не задан sha}" "${WORKFLOW_ID:?не задан workflow-id}" "${BRANCH:?}"

api() {
  local attempt out
  for attempt in 1 2 3; do
    if out=$(gh api "$@"); then
      printf '%s\n' "${out}"
      return 0
    fi
    echo "GitHub API не ответил, попытка ${attempt}" >&2
    sleep $((${RETRY_DELAY:-5} * attempt))
  done
  echo "::error::Не удалось проверить, есть ли сборка новее. Деплой не выполнен, перезапустите прогон." >&2
  return 1
}

# Коммиты ветки, которых нет в нашей сборке.
newer_commits=$(api --paginate "repos/${REPO}/compare/${BUILT_SHA}...${BRANCH}?per_page=100" --jq '.commits[].sha')
builds=$(api "repos/${REPO}/actions/workflows/${WORKFLOW_ID}/runs?branch=${BRANCH}&event=push&per_page=100" \
  --jq '.workflow_runs[] | select(.conclusion == "success") | "\(.head_sha) \(.html_url)"')
if [ -z "${builds}" ]; then
  echo "::error::API не вернул ни одной успешной сборки ${BRANCH}, хотя наша уже завершилась." >&2
  exit 1
fi

newer_build=$(awk 'NR == FNR { newer[$1]; next } $1 in newer { print; exit }' \
  <(printf '%s\n' "${newer_commits}") <(printf '%s\n' "${builds}"))

if [ -n "${newer_build}" ]; then
  read -r newer_sha newer_url <<< "${newer_build}"
  echo "::notice title=Деплой пропущен::Сборка ${BUILT_SHA:0:9} устарела: уже собран более новый коммит ${newer_sha:0:9}, ${newer_url}"
  echo "should-deploy=false" >> "$GITHUB_OUTPUT"
else
  echo "should-deploy=true" >> "$GITHUB_OUTPUT"
fi
