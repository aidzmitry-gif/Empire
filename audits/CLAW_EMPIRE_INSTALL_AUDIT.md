# Аудит установки Claw-Empire v2.0.4

Зафиксирован tag `v2.0.4`, commit `5c928b24ffa55b403fe7c5521d4ac3ac49516137`. Исходная копия находится в `vendor/claw-empire`; хеши записаны в `claw-empire-source-lock.json`.

## Что делает `install.ps1`

`install.ps1` передает управление `scripts/openclaw-setup.ps1`. Тот:

1. проверяет Node.js 22+ и Corepack;
2. включает Corepack и при необходимости активирует последнюю pnpm;
3. выполняет `pnpm install` без `--frozen-lockfile`;
4. копирует `.env.example` в `.env`;
5. генерирует `OAUTH_ENCRYPTION_SECRET` и `INBOX_WEBHOOK_SECRET`;
6. может добавить путь к найденному OpenClaw config;
7. выполняет `pnpm setup`, который меняет `AGENTS.md`;
8. запускает сервер только при параметре `-Start`.

Поэтому one-click installer для первого пилота не используется. Зависимости устанавливаются вручную с `pnpm install --frozen-lockfile`, а окружение создается из проверенного `config/claw-empire.env.example`.

## Изменение `AGENTS.md`

`scripts/setup.mjs` записывает блок между маркерами Claw-Empire в начало выбранного `AGENTS.md`, сохраняя остальное содержимое ниже. В v2.0.4 путь по умолчанию — `AGENTS.md` текущего репозитория. Запись в workspace OpenClaw происходит только при явном `--agents-path`.

При каждом `pnpm dev*` или `pnpm start*` выполняется `scripts/auto-apply-v1.0.5.mjs`. Он может создать `.env`, сгенерировать inbox secret, дополнить meeting-параметры и обновить проектный `AGENTS.md`, если обязательные маркеры отсутствуют.

## LAN-аутентификация

- `/healthz` и некоторые служебные пути публичны;
- остальные `/api/*` требуют session cookie или `Authorization: Bearer <API_AUTH_TOKEN>`;
- удаленный `/api/auth/session` принимает только корректный Bearer token, после чего выдает HttpOnly SameSite=Strict cookie;
- WebSocket требует доверенный Origin и ту же аутентификацию; иначе соединение закрывается кодом 1008;
- для LAN надо явно задать `ALLOWED_ORIGINS` и сильный `API_AUTH_TOKEN`.

## Вывод

Код допускает безопасный LAN-пилот, но автоматический installer имеет слишком широкие побочные эффекты для первого запуска. Рекомендуется ручная установка, loopback smoke test, резервная копия SQLite и секретов, затем отдельное правило брандмауэра для домашней подсети.
