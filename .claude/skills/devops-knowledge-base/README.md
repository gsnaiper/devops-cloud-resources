# DevOps Knowledge Base Manager

**Archetype**: `doc-ops` (Documentation Operations)
**Version**: 0.1.0
**Owner**: cmakkaya

## Overview

Централизованная система управления базой знаний DevOps и Cloud с автоматической индексацией, поиском, валидацией ссылок и обновлением документации.

### Основные возможности

- **Автоматическая индексация**: Сканирование и индексация всех ресурсов (PDF, Markdown, изображения)
- **Умный поиск**: Быстрый поиск по всему содержимому репозитория
- **Валидация ссылок**: Проверка актуальности внешних ссылок
- **Статистика**: Генерация детальной статистики по репозиторию
- **Параллельные агенты**: Выполнение задач через микро-агентов
- **Общая шина контекста**: Обмен данными между навыками через configurable backend

## Быстрый старт

### 1. Проверка окружения

```bash
bash ./.claude/skills/devops-knowledge-base/scripts/env-check.sh
```

### 2. Запуск самотестирования

```bash
bash ./.claude/skills/devops-knowledge-base/scripts/self-test.sh
```

### 3. Индексация документов

```bash
bash ./.claude/skills/devops-knowledge-base/scripts/skill-run.sh index
```

### 4. Поиск в документации

```bash
bash ./.claude/skills/devops-knowledge-base/scripts/skill-run.sh search kubernetes
```

### 5. Генерация статистики

```bash
bash ./.claude/skills/devops-knowledge-base/scripts/skill-run.sh stats
```

## Архитектура

```
.claude/skills/devops-knowledge-base/
├── skill.yaml              # Дескриптор навыка
├── README.md               # Эта документация
├── templates/
│   ├── bus.config.yaml     # Конфигурация шины контекста
│   └── skill.env.example   # Пример переменных окружения
├── scripts/
│   ├── bus.sh              # Интерфейс шины (multi-backend)
│   ├── skill-run.sh        # Главная точка входа
│   ├── self-test.sh        # Самотестирование
│   ├── env-check.sh        # Проверка окружения
│   ├── agents-runner.sh    # Запуск микро-агентов
│   └── skill-undo.sh       # Откат навыка
├── hooks/
│   ├── pre-commit          # Pre-commit hook (≤10s)
│   ├── pre-push            # Pre-push hook (≤60s)
│   └── post-skill-run.d/
│       ├── 10-docs-update.sh   # Авто-обновление документации
│       └── 20-emit-metrics.sh  # Сбор метрик
└── agents/
    ├── README.md                   # Документация агентов
    ├── agent.doc-indexer.sh        # Индексация документов
    ├── agent.link-checker.sh       # Проверка ссылок
    └── agent.stats-collector.sh    # Сбор статистики
```

## Context Bus (Шина контекста)

Навык использует унифицированную шину для обмена данными с другими навыками и агентами.

### Поддерживаемые бэкенды

| Backend | Описание | Зависимости | Use Case |
|---------|----------|-------------|----------|
| `json` | Локальный JSONL файл | Нет | Разработка, прототипирование |
| `sqlite` | SQLite база данных | sqlite3 | Структурированные запросы |
| `redis` | Redis key-value store | redis-cli | Распределенные системы |
| `graph` | Neo4j граф | cypher-shell | Сложные связи |

### Переключение бэкенда

```bash
# JSON (по умолчанию)
BUS_BACKEND=json bash scripts/skill-run.sh index

# SQLite
BUS_BACKEND=sqlite bash scripts/skill-run.sh index

# Redis
export REDIS_URL="redis://localhost:6379/0"
BUS_BACKEND=redis bash scripts/skill-run.sh index

# Neo4j
export NEO4J_URI="bolt://localhost:7687"
export NEO4J_PASSWORD="your_password"
BUS_BACKEND=graph bash scripts/skill-run.sh index
```

### Использование шины в коде

```bash
source ./.claude/skills/devops-knowledge-base/scripts/bus.sh

# Публикация события
publish_event "my.topic" '{"message":"hello","value":42}'

# Чтение событий
read_events "my.topic" 10

# Key-Value storage
put_kv "my_key" "my_value"
value=$(get_kv "my_key")
```

## Команды

### index - Индексация документов

```bash
bash scripts/skill-run.sh index
```

Сканирует и индексирует все ресурсы в `resources/`:
- PDF файлы (AWS, Azure, GCP, DevOps, Cheatsheets)
- Markdown документы
- Создает searchable индекс в `context/docs/index.json`

### search - Поиск

```bash
bash scripts/skill-run.sh search <query>

# Примеры
bash scripts/skill-run.sh search kubernetes
bash scripts/skill-run.sh search terraform
bash scripts/skill-run.sh search "aws lambda"
```

Ищет совпадения в:
- README файлах
- Именах файлов в `resources/`
- Возвращает до 50 результатов

### validate-links - Проверка ссылок

```bash
bash scripts/skill-run.sh validate-links

# Быстрый режим (пропускает проверку)
FAST=1 bash scripts/skill-run.sh validate-links
```

Проверяет все внешние ссылки в Markdown файлах на доступность.

### stats - Статистика

```bash
bash scripts/skill-run.sh stats
```

Генерирует детальную статистику:
- Количество файлов по типам (PDF, MD, images)
- Разбивка по категориям (AWS, Azure, GCP, DevOps, etc.)
- Размеры директорий
- Git статистика

### agents - Запуск микро-агентов

```bash
bash scripts/skill-run.sh agents

# С ограничением параллельности
AGENTS_MAX=2 bash scripts/skill-run.sh agents
```

Запускает параллельных агентов:
- `doc-indexer` - индексация документов
- `link-checker` - проверка ссылок
- `stats-collector` - сбор статистики

### all - Выполнить все задачи

```bash
bash scripts/skill-run.sh all

# Быстрый режим
FAST=1 bash scripts/skill-run.sh all
```

## Переменные окружения

Скопируйте `.claude/skills/devops-knowledge-base/templates/skill.env.example` в `.env` и настройте:

```bash
# Бэкенд шины
BUS_BACKEND=json                # json | sqlite | redis | graph

# Redis (если BUS_BACKEND=redis)
REDIS_URL=redis://localhost:6379/0

# Neo4j (если BUS_BACKEND=graph)
NEO4J_URI=bolt://localhost:7687
NEO4J_USER=neo4j
NEO4J_PASSWORD=your_password

# Производительность
AGENTS_MAX=4                    # Макс. параллельных агентов
FAST=0                          # 1 = пропустить тяжелые проверки
SKIP_HOOKS=0                    # 1 = пропустить git hooks

# Логирование
LOG_LEVEL=INFO                  # DEBUG | INFO | WARN | ERROR

# Навык-специфичные
LINK_CHECK_ENABLED=true
LINK_CHECK_TIMEOUT=10           # секунды
SEARCH_MAX_RESULTS=50
```

## Git Hooks

### Pre-commit (≤10 секунд)

Быстрые проверки перед коммитом:
- Наличие required tools
- Целостность структуры навыка
- Проверка на секреты
- Валидация JSON/YAML файлов

```bash
# Пропустить hooks
SKIP_HOOKS=1 git commit -m "message"
```

### Pre-push (≤60 секунд)

Проверки перед push:
- Запуск self-test в FAST режиме
- Аудит истории на секреты

```bash
# Пропустить hooks
SKIP_HOOKS=1 git push
```

### Post-skill-run hooks

Автоматически выполняются после каждой команды навыка:

**10-docs-update.sh** (≤15s):
- Обновляет `context/docs/INDEX.md`
- Проверяет Last-Modified даты официальных docs
- Публикует событие `docs.index.updated`

**20-emit-metrics.sh** (≤15s):
- Собирает метрики выполнения
- Публикует событие `metrics.collected`
- Сохраняет в bus под ключом `last_metrics`

## Микро-агенты

Агенты выполняются параллельно и обмениваются данными через шину контекста.

### Доступные агенты

**agent.doc-indexer.sh**
Индексирует PDF и Markdown файлы, извлекает метаданные.

**agent.link-checker.sh**
Проверяет внешние ссылки в документации на доступность.

**agent.stats-collector.sh**
Собирает детальную статистику по репозиторию.

### Создание собственного агента

1. Создайте файл `agents/agent.<name>.sh`
2. Сделайте исполняемым: `chmod +x agents/agent.<name>.sh`
3. Используйте шину для коммуникации:

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
source "$SKILL_DIR/scripts/bus.sh"

# Выполните работу
result='{"agent":"my-agent","status":"ok"}'

# Опубликуйте результат
publish_event "devops-knowledge-base.results" "$result"
```

## Официальная документация

Навык автоматически отслеживает актуальность официальной документации:

- [Kubernetes](https://kubernetes.io/docs/home/)
- [Docker](https://docs.docker.com/)
- [Terraform](https://developer.hashicorp.com/terraform/docs)
- [Ansible](https://docs.ansible.com/)
- [AWS](https://docs.aws.amazon.com/)
- [Azure](https://learn.microsoft.com/en-us/azure/)
- [Google Cloud](https://cloud.google.com/docs)
- [Prometheus](https://prometheus.io/docs/introduction/overview/)
- [Grafana](https://grafana.com/docs/)
- [Jenkins](https://www.jenkins.io/doc/)

Последняя проверка обновляется автоматически при каждом запуске навыка.

## Использование в CI/CD

### GitHub Actions

```yaml
name: Knowledge Base Update
on: [push]
jobs:
  update:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Install dependencies
        run: |
          sudo apt-get update
          sudo apt-get install -y jq
      - name: Run skill
        run: |
          bash ./.claude/skills/devops-knowledge-base/scripts/skill-run.sh all
      - name: Commit changes
        run: |
          git config user.name "GitHub Actions"
          git config user.email "actions@github.com"
          git add context/docs/
          git commit -m "Auto-update knowledge base index" || true
          git push
```

### Локальный запуск

```bash
# Полная проверка
bash ./.claude/skills/devops-knowledge-base/scripts/self-test.sh

# Индексация + статистика + валидация
bash ./.claude/skills/devops-knowledge-base/scripts/skill-run.sh all

# Быстрый режим (без сетевых проверок)
FAST=1 bash ./.claude/skills/devops-knowledge-base/scripts/skill-run.sh all
```

## Облачное развертывание

Навык может работать в облачных средах с подключением к внешним хранилищам.

### AWS Lambda + Redis

```bash
# Установите переменные окружения в Lambda
BUS_BACKEND=redis
REDIS_URL=redis://your-elasticache.amazonaws.com:6379

# Упакуйте навык
zip -r skill.zip .claude/skills/devops-knowledge-base/
```

### Kubernetes

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: knowledge-base-update
spec:
  schedule: "0 2 * * *"  # Ежедневно в 2:00
  jobTemplate:
    spec:
      template:
        spec:
          containers:
          - name: skill-runner
            image: your-registry/devops-kb-skill:latest
            env:
            - name: BUS_BACKEND
              value: "redis"
            - name: REDIS_URL
              valueFrom:
                secretKeyRef:
                  name: redis-credentials
                  key: url
            command:
            - bash
            - ./.claude/skills/devops-knowledge-base/scripts/skill-run.sh
            - all
          restartPolicy: OnFailure
```

## Troubleshooting

### Проблема: "Missing tool: jq"

```bash
# Ubuntu/Debian
sudo apt-get install jq

# MacOS
brew install jq

# CentOS/RHEL
sudo yum install jq
```

### Проблема: "Permission denied" при запуске скриптов

```bash
chmod +x ./.claude/skills/devops-knowledge-base/scripts/*.sh
chmod +x ./.claude/skills/devops-knowledge-base/agents/*.sh
```

### Проблема: Hooks не срабатывают

```bash
# Установите hooks в .git/hooks
cd .git/hooks
ln -sf ../../.claude/skills/devops-knowledge-base/hooks/pre-commit pre-commit
ln -sf ../../.claude/skills/devops-knowledge-base/hooks/pre-push pre-push
chmod +x pre-commit pre-push
```

### Проблема: Redis connection failed

```bash
# Проверьте доступность Redis
redis-cli -u redis://localhost:6379 ping

# Или вернитесь к JSON backend
BUS_BACKEND=json bash scripts/skill-run.sh index
```

## Удаление навыка

```bash
bash ./.claude/skills/devops-knowledge-base/scripts/skill-undo.sh
```

Это удалит:
- Директорию навыка
- Сгенерированные файлы контекста
- Bus данные

Для полного отката коммитов:

```bash
git log --oneline  # Найдите SHA коммита
git reset --hard <SHA>
git push --force-with-lease origin <branch>
```

## Производительность

### Бюджеты времени

- **Pre-commit hook**: ≤10 секунд
- **Pre-push hook**: ≤60 секунд
- **Post-skill-run hooks**: ≤15 секунд каждый
- **Агенты**: ≤300 секунд каждый

### Оптимизация

```bash
# Используйте FAST режим
FAST=1 bash scripts/skill-run.sh all

# Ограничьте параллельность
AGENTS_MAX=2 bash scripts/skill-run.sh agents

# Пропустите тяжелые проверки
LINK_CHECK_ENABLED=false bash scripts/skill-run.sh all
```

## Безопасность

- ✅ Секреты читаются только из переменных окружения
- ✅ Маскирование секретов в логах
- ✅ Аудит событий через шину
- ✅ Проверка на случайные коммиты секретов
- ✅ `.gitignore` для чувствительных файлов

### Проверка безопасности

```bash
# Аудит текущих файлов
grep -r "password\|secret\|api_key" --exclude-dir=.git .

# Проверка истории git
git log --all --full-history -S "password"
```

## Contributing

Для добавления новых агентов, команд или улучшений:

1. Fork репозитория
2. Создайте feature branch
3. Добавьте тесты в `scripts/self-test.sh`
4. Обновите документацию
5. Создайте Pull Request

## Лицензия

MIT License - см. [LICENSE](../../../LICENSE)

## Поддержка

- Issues: https://github.com/cmakkaya/devops-cloud-resources/issues
- LinkedIn: https://www.linkedin.com/in/cumhurakkaya/
- Medium: https://cmakkaya.medium.com/

---

**Happy Knowledge Managing! 📚**
