# lab3-mlops-kubeflow

[![ci](https://github.com/<GITHUB_USER>/lab3-mlops-kubeflow/actions/workflows/ci.yml/badge.svg)](https://github.com/<GITHUB_USER>/lab3-mlops-kubeflow/actions/workflows/ci.yml)

**Практичний проєкт № 3. Створення MLOps pipeline** з курсу «DevOps та основи Cloud-застосунків» (Адміністрування Unix-подібних операційних систем), Харківський національний університет радіоелектроніки.

**Автор:** Кузнецова Мирослава, група ІТШІ-24-1

Проєкт розгортає платформу Kubeflow Pipelines у локальних кластерах k3s (k3d), запускає ML-конвеєр діагностики пухлин і доводить його до GitOps-схеми з Argo CD та deployKF з автоматичним перенавчанням моделі за розкладом.

---

## Що реалізовано

| Рівень | Що зроблено | Де дивитися |
|---|---|---|
| Підготовка | Docker, kubectl, k3d (k3s), Traefik та Kubernetes Dashboard | `scripts/10-cluster.sh`, `scripts/30-dashboards.sh`, `k8s/medium/` |
| Середній (75–89) | Kubeflow Pipelines 2.18.3 у k3d, простий ML-пайплайн, логи, звіти `kubectl` | `scripts/20-install-kfp.sh`, `pipeline/`, `k8s/medium/` |
| Високий (90–95) | Окремий кластер k3d, Argo CD 2.10.11 з плагіном deployKF, Kubeflow через app-of-apps, демонстрація OutOfSync → Synced | `scripts/40-argocd.sh`, `scripts/50-deploykf-sync.sh`, `scripts/60-gitops-demo.sh`, `k8s/high/` |
| 96+ | CD/CT: зміни платформи доставляє Argo CD, перенавчання запускає Recurring Run у KFP | `pipeline/recurring.py`, `.github/workflows/ci.yml` |

---

## ML-пайплайн

**Предметна область:** медична діагностика.
**Дані:** вбудований набір scikit-learn «Breast Cancer Wisconsin», 569 зразків, 30 числових ознак, клас «злоякісна / доброякісна». Завантаження ззовні не потрібне.
**Мета:** навчити класифікатор і видавати прогноз лише тоді, коли якість моделі достатня.

```mermaid
flowchart LR
    A[load-data] --> B[train-model]
    B --> C[evaluate-model]
    C --> D{accuracy >= 0.9?}
    D -- так --> E[predict-sample]
    D -- ні --> F[кінець без прогнозу]
```

Кожен крок виконується в окремому контейнері (Pod) кластера. Крок `quality gate` реалізовано через `dsl.If`.

**Результати на тестовій вибірці (143 зразки):**

| Метрика | Значення |
|---|---|
| accuracy | 0.958 |
| f1 | 0.967 |
| roc_auc | 0.995 |
| матриця помилок `[[TN, FP], [FN, TP]]` | `[[49, 4], [2, 88]]` |

Приклад прогнозу: `patient #7: predicted=malignant (P(malignant)=0.960); actual=malignant; CORRECT`.

---

## Архітектура

Використовуються два окремі кластери.

| Кластер | Призначення | Основні параметри |
|---|---|---|
| `lab3-kfp` | Середній рівень | k3d, 1 server + 1 agent, Traefik, Ingress на порту 8090, KFP 2.18.3 |
| `lab3-dkf` | Високий рівень і CD/CT | k3d, образ `rancher/k3s:v1.30.14-k3s2`, Traefik вимкнено, порти 8080/8443, Argo CD 2.10.11, deployKF v0.1.5 |

У кластері `lab3-dkf` кореневий застосунок `deploykf-app-of-apps` через плагін deployKF генерує 12 дочірніх Application. Їх розгортання йде за sync-wave:

| Хвиля | Застосунки |
|---|---|
| 10 | cert-manager |
| 11 | Istio |
| 19 | Kyverno |
| 20 | istio-gateway |
| 21 | auth (Dex, oauth2-proxy), dashboard |
| 23 | profiles-generator |
| 30 | MinIO, MySQL |
| 50 | Argo Workflows |
| 60 | Kubeflow Pipelines, poddefaults-webhook |

Values задаються прямо в маніфесті застосунку `k8s/high/app-of-apps.yaml`. Вимкнено Katib, Notebooks, Tensorboards, Volumes і Training Operator, залишено Pipelines.

---

## Структура репозиторію

```
lab3-mlops-kubeflow/
├── README.md
├── .github/workflows/ci.yml        # CI: lint + компіляція пайплайна
├── docs/                           # PDF-звіт
├── evidence/                       # логи запусків і скріншоти
├── k8s/
│   ├── medium/
│   │   ├── k3d-kfp.yaml            # конфігурація кластера lab3-kfp
│   │   ├── dashboard-values.yaml   # values Kubernetes Dashboard
│   │   ├── dashboards-ingress.yaml # Ingress для UI
│   │   └── dashboards-traefik.yaml # Traefik dashboard (HelmChartConfig, IngressRoute)
│   └── high/
│       ├── k3d-dkf.yaml                   # конфігурація кластера lab3-dkf
│       ├── argocd-install/                # kustomize: Argo CD + плагін deployKF
│       ├── app-of-apps.yaml               # кореневий Application з values
│       ├── app-of-apps.change-team2.yaml  # зміна values: профіль team-2 (демо GitOps)
│       └── sample-values-0.1.5.yaml       # еталонні values deployKF 0.1.5
├── pipeline/
│   ├── breast_cancer_pipeline.py   # визначення пайплайна (KFP SDK v2)
│   ├── breast_cancer_pipeline.yaml # скомпільований пайплайн (SDK 2.7.0, для deployKF)
│   ├── submit.py                   # запуск пайплайна через SDK
│   ├── recurring.py                # Recurring Run (CT)
│   ├── dex_auth.py                 # вхід через Dex для SDK
│   ├── run_local.py                # локальний runner KFP
│   └── requirements.txt
└── scripts/
    ├── lib.sh                      # спільні функції
    ├── local-run.sh                # запуск пайплайна без кластера
    ├── 10-cluster.sh               # створення кластера k3d
    ├── 20-install-kfp.sh           # встановлення KFP 2.18.3
    ├── 30-dashboards.sh            # Traefik та Kubernetes Dashboard
    ├── 40-argocd.sh                # Argo CD + плагін deployKF
    ├── 45-image-fix.sh             # імпорт образів, що зникли з реєстрів
    ├── 50-deploykf-sync.sh         # синхронізація Application за sync-wave
    ├── 60-gitops-demo.sh           # демо OutOfSync → Synced
    ├── 99-teardown.sh              # видалення кластерів
    └── shots_*.py                  # скріншоти UI (необов'язково)
```

> Файл `pipeline/breast_cancer_pipeline.kfp-2.18*.yaml` містить пайплайн, скомпільований SDK 2.18 для середнього рівня.

---

## Вимоги

| Компонент | Версія / примітка |
|---|---|
| ОС | Linux або Windows + WSL2 (перевірено на WSL2) |
| Docker | з доступом без `sudo` |
| k3d, kubectl, Helm | актуальні версії |
| Python | 3.12 (середній рівень), SDK 2.7.0 для deployKF |
| Ресурси | рекомендовано 16 ГБ RAM і 8 ядер, мінімум для двох кластерів по черзі: 8 ГБ |
| Інтернет | потрібен для завантаження образів і Helm-чартів |

Залежності Python:

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r pipeline/requirements.txt
```

---

## Швидкий старт

Усі команди виконуються з кореня репозиторію. Якщо скрипти не запускаються, виконайте `chmod +x scripts/*.sh`.

### 0. Компіляція пайплайна

```bash
cd pipeline && python breast_cancer_pipeline.py && cd ..
```

### 1. Запуск без кластера (аналог онлайн-практикуму Colab)

```bash
scripts/local-run.sh
```

Скрипт запускає локальний runner усередині контейнера `python:3.12-slim` (на Windows `SubprocessRunner` не працює). Очікуваний результат: `Pipeline 'breast-cancer-mlops' finished with status SUCCESS`.

### 2. Середній рівень: KFP у k3d

```bash
scripts/10-cluster.sh                     # кластер lab3-kfp
scripts/20-install-kfp.sh                 # маніфести kubeflow/pipelines 2.18.3
kubectl -n kubeflow port-forward svc/ml-pipeline-ui 8081:80 &
python pipeline/submit.py                 # відправлення пайплайна й очікування результату
scripts/30-dashboards.sh                  # Traefik та Kubernetes Dashboard
```

UI Kubeflow Pipelines: `http://localhost:8081`.

Перевірка стану через kubectl:

```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl get pods -n kubeflow --field-selector=status.phase=Running
kubectl get workflows -n kubeflow
kubectl get pods -A -o custom-columns='NS:.metadata.namespace,POD:.metadata.name,CONTAINERS:.spec.containers[*].name,IMAGES:.spec.containers[*].image'
kubectl top nodes
```

### 3. Високий рівень: Argo CD + deployKF

```bash
TARGET=dkf scripts/10-cluster.sh          # окремий кластер lab3-dkf
scripts/40-argocd.sh                      # Argo CD 2.10.11 + плагін deployKF
kubectl apply -f k8s/high/app-of-apps.yaml
scripts/45-image-fix.sh                   # обхід недоступних образів (див. нижче)
scripts/50-deploykf-sync.sh               # синхронізація за sync-wave
```

Початковий пароль Argo CD зберігається в секреті кластера:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
kubectl -n argocd port-forward svc/argocd-server 18081:443
```

Стан застосунків:

```bash
kubectl -n argocd get applications
```

### 4. Демонстрація GitOps: OutOfSync → Synced

```bash
scripts/60-gitops-demo.sh
```

Скрипт застосовує змінений маніфест `k8s/high/app-of-apps.change-team2.yaml` (додається профіль `team-2`) і показує:

1. `deploykf-app-of-apps` переходить в **OutOfSync**, потім у **Synced**;
2. `dkf-core--deploykf-profiles-generator` стає **OutOfSync** (профіль відсутній у кластері), після синхронізації **Synced**;
3. у кластері з'являється Namespace `team-2`.

### 5. Запуск пайплайна в deployKF

Шлюз deployKF відповідає лише на ім'я `deploykf.example.com`. Файл hosts не змінюється: ім'я зіставляється з `127.0.0.1` усередині процесу (`pipeline/dex_auth.py`). Для браузера використовується параметр Chrome `--host-resolver-rules`.

```bash
python pipeline/submit.py \
  --host https://deploykf.example.com:8443/pipeline \
  --dex user1@example.com:user1 \
  --namespace team-1 \
  --experiment breast-cancer-dkf
```

> `user1@example.com` / `user1` є публічним тестовим користувачем deployKF за замовчуванням. У реальному середовищі цей обліковий запис потрібно змінити.

Пайплайн для deployKF компілюється SDK 2.7.0, що відповідає бекенду KFP 2.1.0 у deployKF 0.1.5. Повторний запуск з тими самими вхідними даними може показати кроки як `SKIPPED`: це штатне кешування виконавців KFP.

### 6. Recurring Run (CT)

```bash
python pipeline/recurring.py
```

Вираз розкладу KFP має шість полів, секунди йдуть першими:

| Середовище | Вираз | Період |
|---|---|---|
| Середній рівень | `0 */2 * * * *` | кожні 2 хвилини |
| deployKF | `0 */3 * * * *` | кожні 3 хвилини (`retrain-every-3-min`) |

Розклад завершується сам після вказаного `end_time`. Перевірка:

```bash
kubectl get scheduledworkflows -n team-1
kubectl -n kubeflow logs deploy/ml-pipeline-scheduledworkflow | grep "successfully submitted"
```

---

## CI/CD/CT

| Складова | Інструмент | Що відбувається |
|---|---|---|
| **CI** | GitHub Actions (`.github/workflows/ci.yml`) | перевірка YAML і shell-скриптів, компіляція пайплайна на кожен push |
| **CD** | Argo CD + deployKF | зміна values у маніфесті Application → OutOfSync → синхронізація → Synced |
| **CT** | Kubeflow Pipelines Recurring Run | платформа сама запускає перенавчання моделі за cron-розкладом без участі користувача |

---

## Результати

Скріншоти та логи лежать у каталозі [`evidence/`](evidence/).

| Етап | Підтвердження |
|---|---|
| Локальний runner | `Pipeline 'breast-cancer-mlops' finished with status SUCCESS` |
| KFP у k3d | усі кроки та quality gate у статусі SUCCEEDED, accuracy = 0.958 |
| Дашборди | Traefik (`traefik.localhost`), Kubernetes Dashboard, `kfp.localhost` |
| Argo CD | застосунки deployKF у стані Synced / Healthy |
| GitOps | зміна values: OutOfSync → Synced, створення профілю `team-2` |
| CT | запуски `retrain-every-3-min` створюються за розкладом автоматично |

---

## Відомі проблеми та рішення

Стек deployKF 0.1.5 вийшов у 2024 році, а зовнішні ресурси, на які він посилається, з того часу змінилися. Виправлення винесено у скрипти цього проєкту, код сторонніх репозиторіїв не змінювався.

| Проблема | Причина | Рішення |
|---|---|---|
| Збій sync застосунку Istio | Helm-репозиторій `istio-release.storage.googleapis.com` повертає HTTP 403 | виправлення плагіна: використання `blob.istio.io` |
| MinIO не стає Healthy | образи Bitnami видалені зі стандартного реєстру | імпорт образів `bitnamilegacy` (`scripts/45-image-fix.sh`) |
| Помилка Kubernetes Dashboard | офіційний репозиторій чарту переїхав, проєкт архівовано | `kubernetes-retired.github.io/dashboard` |
| Вхід у Kubernetes Dashboard не працює по HTTP | потрібен захищений контекст (cookie) | `kubectl port-forward` на HTTPS |
| `Error in retrieving artifact preview` для `cls_metrics` | особливість KFP 2.18.3 | значення метрик доступні в артефакті `metrics` та у виводі кроку |

---

## Видалення середовища

```bash
scripts/99-teardown.sh
```

Або вручну:

```bash
k3d cluster delete lab3-kfp lab3-dkf
```

---

## Матеріали звіту

- Звіт у PDF: [`docs/`](docs/)
- Документація: [Kubeflow](https://www.kubeflow.org/), [deployKF](https://www.deploykf.org/), [Argo CD](https://argo-cd.readthedocs.io/), [k3d](https://k3d.io/)
- Методичні вказівки: практичний проєкт № 3 «Створення ML Ops pipeline»
