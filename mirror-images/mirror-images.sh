#!/usr/bin/env bash
# Пуш локальных образов в ещё один registry. Входы — в action.yml.
set -euo pipefail

: "${IMAGES:?}" "${TARGET_REGISTRY:?}" "${VERSION:?}"
PUSH_LATEST="${PUSH_LATEST:-true}"
source_tag="${SOURCE_TAG:-$VERSION}"

tags=( "${VERSION,,}" )
# Регистр не важен: calculate-version отдаёт is-release как True/False.
case "${PUSH_LATEST,,}" in
  true) tags+=( latest ) ;;
  false) ;;
  *)
    echo "::error::push-latest должен быть true или false, получено: '${PUSH_LATEST}'"
    exit 1
    ;;
esac

# Сначала проверяем все исходные образы, чтобы опечатка не оставила зеркало обновлённым наполовину.
sources=()
targets=()
while IFS= read -r line; do
  [ -z "$line" ] && continue
  name="${line%%=*}"
  target="${line#*=}"
  if [[ "$line" != *=* || -z "$name" || -z "$target" ]]; then
    echo "::error::Ожидается '<локальный-образ>=<имя-в-registry>', получено: $line"
    exit 1
  fi
  if ! docker image inspect "${name}:${source_tag}" > /dev/null 2>&1; then
    echo "::error::Нет локального образа ${name}:${source_tag}"
    exit 1
  fi
  sources+=( "${name}:${source_tag}" )
  targets+=( "${TARGET_REGISTRY}/${target}" )
done <<< "$IMAGES"

if [ "${#sources[@]}" -eq 0 ]; then
  echo "::error::Список images пуст"
  exit 1
fi

for i in "${!sources[@]}"; do
  for tag in "${tags[@]}"; do
    docker tag "${sources[$i]}" "${targets[$i]}:${tag}"
    docker push --quiet "${targets[$i]}:${tag}"
  done

  # Docker помнит дайджест образа в каждом registry, куда его пушили. Расхождение не ошибка (образ тот же,
  # отличается сжатие слоёв), но сверять деплои двух облаков по дайджесту тогда нельзя.
  digests=$(docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "${sources[$i]}")
  echo "$digests"
  if [ "$(sed -n 's/.*@//p' <<< "$digests" | sort -u | wc -l)" -gt 1 ]; then
    echo "::warning::Дайджесты ${sources[$i]} в разных registry не совпали"
  fi
done
