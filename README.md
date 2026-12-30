# deploy-actions

Composite GitHub Actions для деплоя проектов joinrpg (Selectel Managed Kubernetes + Container Registry).

## Actions

| Action | Назначение |
|---|---|
| `setup-kubectl-context` | Установка kubectl v1.35.9 и kube-контекста из YAML Secret'а сервис-аккаунта |
| `selectel-cr-login` | Логин в Container Registry Selectel (обёртка docker/login-action) |
| `resolve-image-digests` | Резолвит digest'ы образов по тегу, отдаёт блок `images:` для kustomization |
| `render-deploy-manifests` | Пишет KUBESECRET_* в .env, дописывает secretGenerator и images в kustomization, рендерит в `kustomize_output/` |
| `apply-with-prune` | `kubectl apply --prune` с allowlist и ожиданием rollout'ов |
| `run-db-migrations` | Прогон миграций БД как k8s-Job с ожиданием и диагностикой |
| `calculate-version` | SemVer-версия по GitHubFlow из git-истории (ветки/теги) |
| `check-newer-build` | Для автодеплоя по `workflow_run`: не выкатывать сборку, если уже собран более новый коммит |
| `publish-dotnet-containers` | Сборка образов через `dotnet publish /t:PublishContainer` и пуш в registry |
| `mirror-images` | Пуш уже собранных локальных образов в ещё один registry без пересборки |
| `yandex-mirror` | Всё зеркало в Yandex одним шагом: образы из артефакта, вход через GitHub OIDC, пуш. `environment` и `id-token: write` задаёт job проекта |
| `mark-deployed-images` | После выкатки ставит развёрнутым образам тег `prod-<версия>`, чтобы чистка registry их не удалила |

Контракты входов/выходов — в `action.yml` каждого action.

## Шаблоны

`templates/base` — скелет kustomize-манифестов (Deployment, Service, HTTPRoute,
PodDisruptionBudget, Job мигратора) для новых проектов с единой меткой
`managed-by-kustomize=true`. См. `templates/README.md`.

## Версионирование

Потребители закрепляются на точной версии: `joinrpg/deploy-actions/<action>@v1.2.1` (последняя — в
[Releases](https://github.com/joinrpg/deploy-actions/releases)). Actions получают kube-секреты и деплоят
прод, поэтому изменения этого репозитория доходят до проекта только через PR в его репозитории, с его CI.
Все actions в одном проекте держим на одной версии.

Сторонние actions внутри наших закреплены по SHA (версия — в комментарии рядом), чтобы и они не менялись без
нашего релиза. Обновляет их Dependabot, у потребителей обновление появится с нашим следующим релизом.

- Точные версии (`v1.1` и новее) не двигаем и не удаляем. Любое изменение, включая исправление, — новый релиз.
- Номер всегда из трёх чисел: исправление — `v1.2.2`, совместимое изменение (новый action, новый необязательный
  вход) — `v1.3.0`, изменение или удаление входов и другие ломающие изменения — `v2.0.0`. Двухчастные номера
  (`v1.1`, `v1.2`) больше не выпускаем: с них Dependabot не предложит ни одного трёхчастного, даже `v1.3.0`.
  Проекты, оставшиеся на таких номерах, один раз переводим вручную.
- Обновления у потребителей предлагает Dependabot, если в нём включена экосистема `github-actions`. Срочное исправление
  нужно поднять во всех репозиториях, не дожидаясь его расписания.

Тег `v1` раньше двигался вслед за `main`. Теперь он заморожен на `49b88fc` (до `v1.1`) и будет удалён,
когда все потребители перейдут на точные версии. Новым проектам его не использовать.

## Выпуск версии

- В `main` вливаем только после зелёного CI (actionlint и fixture-тесты) и ревью изменений.
- Релиз — GitHub Release с новым тегом на последнем коммите `main`. В описании — что изменилось, отдельно —
  изменения поведения существующих actions.
- Пуш и удаление тегов в этом репозитории запрещены ruleset'ом для всех, кроме администраторов
  (обход намеренно узкий).

## Конвенция секретов

Actions не имеют доступа к контекстам `secrets`/`vars` — все секреты передаются
входными параметрами из вызывающего workflow. Общепринятые имена:

- `SELECTEL_CR_USERNAME`, `SELECTEL_CR_PASSWORD` — Container Registry Selectel;
- `SELECTEL_K8S_SERVER` — API-сервер кластера;
- `SELECTEL_DEPLOY_SA_SECRET` — YAML Secret токена сервис-аккаунта деплоя;
- `KUBESECRET_*` — секреты приложения, целиком уходящие в k8s-Secret.

Контракты входов/выходов — в `action.yml` каждого action.
