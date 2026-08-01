# Гермес — локальная команда ИИ-сотрудников

Этот каталог содержит переносимый комплект для первого безопасного запуска системы:

- Mini №1 — Paperclip, база управления, Graphify и журналы;
- Mac Studio — основной inference-узел и сложные роли;
- Mini №2 — быстрые и фоновые исполнители;
- ноутбук — разработка, браузерная панель и администрирование, без постоянных серверных служб.

Первый пилот использует пять сотрудников: личного помощника, координатора, аналитика, контролера качества и Архивариуса. Личный помощник служит единым входом владельца в команду, ежедневный обзор работает только на чтение, а Архивариус готовит проверяемые предложения по обновлению памяти всех проектов. Канонические файлы, Git, календарь, сообщения, настройки VPN и внешние системы не меняются без отдельного подтверждения человека.

Текущее состояние работ записано в `IMPLEMENTATION_STATUS.md`.

Графический вариант на базе Claw-Empire оценен отдельно в `CLAW_EMPIRE_EVALUATION.md`; для следующего пилота он рекомендован вместо одновременного запуска с Paperclip.

## Что уже готово

- `config/nodes.example.json` — реестр четырех устройств;
- `config/model-routing.example.json` — предварительная маршрутизация моделей;
- `agents/` — инструкции личного помощника, координатора, аналитика, контролера качества и Архивариуса;
- `workflows/daily-portfolio-brief.md` — пилотный процесс;
- `workflows/knowledge-maintenance.md` — безопасное поддержание памяти портфеля через предложения и подтверждение человека;
- `workflows/owner-daily-brief.md` — личная дневная сводка и единая очередь решений владельца;
- `workflows/conversation-memory-ingest.md` — локальная расшифровка и распределение подтвержденных знаний из разговоров по проектам;
- `workflows/schemas/daily-portfolio-brief.schema.json` — контракт результата;
- `workflows/schemas/knowledge-change-proposal.schema.json` — контракт предложения Архивариуса;
- `workflows/schemas/owner-daily-brief.schema.json` — контракт личной сводки и черновиков действий;
- `workflows/schemas/conversation-memory-proposal.schema.json` — контракт классификации записи и проектных предложений;
- `scripts/windows/Collect-AINodeInventory.ps1` — безопасная инвентаризация Windows;
- `scripts/windows/Test-AINodeReadiness.ps1` — проверка готовности Mini №1;
- `scripts/windows/New-PortfolioEvidenceSnapshot.ps1` — детерминированный снимок ручных статусов и метаданных графа;
- `scripts/windows/Invoke-GraphifyQuery.ps1` — ограниченный read-only вызов Graphify;
- `scripts/windows/Test-AINetwork.ps1` — проверка доступности сервисов по LAN без Tailscale;
- `scripts/windows/Test-LMStudioModel.ps1` — воспроизводимый тест модели на соблюдение статусов и JSON;
- `scripts/windows/Test-ClawEmpireApi.ps1` — read-only проверка health, авторизации, сотрудников и задач;
- `scripts/windows/Import-ConversationRecording.ps1` — безопасный импорт записи или транскрипта с SHA-256 и подтверждением права на обработку;
- `scripts/windows/Invoke-ErpConversationTranscription.ps1` — локальная расшифровка через уже установленный в CRM ERP `faster-whisper`; две дорожки размечаются ролями `owner` и `counterparty`;
- `scripts/Validate-Implementation.ps1` — локальная проверка комплекта;
- `deployment/MINI1_RUNBOOK.md` — порядок запуска управляющего узла.

## Следующий запуск

На Mini №1 скопировать этот каталог, открыть PowerShell и выполнить:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\windows\Collect-AINodeInventory.ps1 -OutputPath .\reports\mini1-inventory.json
.\scripts\windows\Test-AINodeReadiness.ps1 -OutputPath .\reports\mini1-readiness.json
```

Эти команды только читают состояние устройства и записывают два отчета внутрь каталога `reports`. Установку Paperclip следует начинать после проверки этих файлов и выбора ОС Mini №1.

## Правила безопасности пилота

- нет Tailscale и изменений существующего VPN;
- нет публикации портов в интернет;
- доступ к панели только из домашней LAN и с авторизацией;
- секреты хранятся в локальном `.env`, который не коммитится;
- любые изменения проектов требуют отдельного задания и подтверждения человека;
- вывод Graphify обязан содержать источники; недоказанные выводы помечаются как предположения.
