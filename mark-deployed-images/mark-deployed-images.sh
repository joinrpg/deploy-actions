#!/usr/bin/env bash
# Второй тег на развёрнутых образах. Входы — в action.yml.
set -euo pipefail

: "${IMAGES_YAML:?}" "${PREFIX:?}"

# Сначала разбираем весь список, чтобы ошибка в нём не оставила помеченной только часть образов.
repos=()
digests=()
tags=()
repo=''
open=''  # запись начата, но её newTag ещё не встретился
while IFS= read -r line; do
  line="${line%$'\r'}"
  case "$line" in
    '- name: '*)
      if [ -n "$open" ]; then
        echo "::error::Нет newTag в записи '${open}'"
        exit 1
      fi
      open="$line"
      ;;
    '  newName: '*) repo="${line#*newName: }" ;;
    '  newTag: '*)
      ref="${line#*newTag: }"
      version="${ref%%@*}"
      digest="${ref#*@}"
      if [[ -z "$repo" || -z "$version" || ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
        echo "::error::Ожидается newName и newTag вида версия@sha256:…, получено: '${repo}' '${ref}'"
        exit 1
      fi
      if [ "$version" = latest ]; then
        version="${digest:7:12}"
      fi
      repos+=( "$repo" )
      digests+=( "$digest" )
      tags+=( "${PREFIX}${version}" )
      repo=''
      open=''
      ;;
    *[![:space:]]*)
      echo "::error::Непонятная строка в images-yaml: $line"
      exit 1
      ;;
  esac
done <<< "$IMAGES_YAML"

if [ "${#repos[@]}" -eq 0 ] || [ -n "$open" ]; then
  echo "::error::В images-yaml нет образов или у последнего нет newTag"
  exit 1
fi

for i in "${!repos[@]}"; do
  target="${repos[$i]}:${tags[$i]}"
  # Без --prefer-index=false buildx может завернуть образ в индекс, и дайджест станет другим.
  docker buildx imagetools create --prefer-index=false --tag "$target" "${repos[$i]}@${digests[$i]}"
  actual=$(docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "$target")
  if [ "$actual" != "${digests[$i]}" ]; then
    echo "::error::${target} указывает на ${actual}, а развёрнут ${digests[$i]}"
    exit 1
  fi
  echo "${target} -> ${actual}"
done
