#!/usr/bin/env bash
# Тесты check-newer-build.sh на подменённом gh. Нужен jq.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
stubs=$(mktemp -d)
cp "$root/tests/check-newer-build/stubs/gh" "$stubs/gh"
chmod +x "$stubs/gh"
export PATH="$stubs:$PATH" REPO=o/r BUILT_SHA=aaa WORKFLOW_ID=1 BRANCH=master RETRY_DELAY=0
failed=0

run() { # sha:conclusion — сборка в ответе API
  printf '{"head_sha":"%s","conclusion":%s,"html_url":"https://example.invalid/%s"}' "$1" "$2" "$1"
}

check() { # имя, ожидание (true/false/error), ответ compare, ответ runs
  local out actual
  out=$(mktemp)
  if STUB_COMPARE="$3" STUB_RUNS="$4" GITHUB_OUTPUT="$out" \
    bash "$root/check-newer-build/check-newer-build.sh" > /dev/null 2>&1; then
    actual=$(sed -n 's/^should-deploy=//p' "$out")
  else
    actual=error
    [ ! -s "$out" ] || actual="error с непустым output"
  fi
  if [ "$actual" = "$2" ]; then
    echo "ok: $1"
  else
    echo "::error::$1: ожидали $2, получили $actual"
    failed=1
  fi
}

none='{"commits":[]}'
newer='{"commits":[{"sha":"bbb"},{"sha":"ccc"}]}'
own=$(run aaa '"success"')
old=$(run 999 '"success"')

check "наш коммит последний" true "$none" "{\"workflow_runs\":[$own,$old]}"
check "новый коммит уже собран" false "$newer" "{\"workflow_runs\":[$(run ccc '"success"'),$own]}"
check "новый коммит собран, но ещё более новый собирается" false "$newer" "{\"workflow_runs\":[$(run ccc null),$(run bbb '"success"'),$own]}"
check "новая сборка ещё идёт" true "$newer" "{\"workflow_runs\":[$(run ccc null),$own]}"
check "новые сборки упали или отменены" true "$newer" "{\"workflow_runs\":[$(run ccc '"failure"'),$(run bbb '"cancelled"'),$own]}"
check "сравнение коммитов недоступно" error "" "{\"workflow_runs\":[$own]}"
check "список сборок недоступен" error "$none" ""
check "список сборок пуст" error "$none" '{"workflow_runs":[]}'

exit $failed
