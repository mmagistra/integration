# Сервис синхронизации каталога деталей (CMS -> PostgreSQL -> Report API)

Проект интеграционного сервиса для курсовой работы по дисциплине «Интеграция систем».
Решение реализовано на базе платформы **n8n** и реляционной СУБД **PostgreSQL**.

Спецификация API сервисов: `http://92.255.174.57:8080/swagger-ui/index.html`

---

## Архитектура решения

Сервис реализует два основных потока интеграции:

1. **Поток 1: Синхронизация данных CMS с исторической БД**
   - Периодический опрос API учетной системы (`GET /cms/spares`) с обработкой постраничной пагинации (`page`, `size=10`) до получения пустого ответа. Авторизация — HTTP Basic Auth.
   - Атомарное обновление каталога в PostgreSQL (`spares_catalog`) с сохранением историчности:
     - Новые позиции добавляются в базу (`is_active = TRUE`).
     - Изменившиеся позиции обновляются, фиксируя дату изменения (`last_updated_at = NOW()`).
     - Позиции, выбывшие из CMS, не удаляются физически, а помечаются как архивные (`is_active = FALSE`, `archived_at = NOW()`).

2. **Поток 2: Формирование и отправка отчета в Report API**
   - Получение актуального JWT/Bearer токена через эндпоинт `POST /auth/token`.
   - Выгрузка актуальных записей через SQL-представление `v_active_spares_report`.
   - Генерация CSV-файла строго по спецификации:
     - Кодировка: UTF-8 без BOM.
     - Разделитель колонок: `;`.
     - Перенос строк: `\n`.
     - Без строки заголовков.
     - Формат колонок: `spareCode;spareName;spareDescription;spareType;spareStatus;price;quantity;updatedAt`.
   - Загрузка сформированного отчета в `POST /report/csv` методом POST с заголовком `Authorization: Bearer <token>`.
   - Автоматический запрос статуса проверки и оценки студента через эндпоинт `GET /students/{studentId}/results`.

---

## Структура базы данных

Таблица `spares_catalog` (`init.sql`):

| Поле | Тип | Описание |
|---|---|---|
| `spare_code` | VARCHAR(64) | Первичный ключ (код детали) |
| `name` | VARCHAR(255) | Название детали |
| `description` | TEXT | Описание детали |
| `part_type` | VARCHAR(64) | Тип запасной части |
| `status` | VARCHAR(64) | Статус детали |
| `price` | NUMERIC(12, 2) | Стоимость |
| `quantity` | INTEGER | Количество на складе |
| `cms_updated_at` | VARCHAR(64) | Дата обновления в CMS |
| `is_active` | BOOLEAN | Флаг наличия детали в актуальном остатке CMS |
| `first_synced_at` | TIMESTAMPTZ | Время первого добавления в локальную БД |
| `last_updated_at` | TIMESTAMPTZ | Время последней синхронизации записи |
| `archived_at` | TIMESTAMPTZ | Время выбытия позиции из CMS |

Для построения отчета создано представление `v_active_spares_report`, отдающее только актуальные позиции с отформатированной ценой:
```sql
CREATE OR REPLACE VIEW v_active_spares_report AS
SELECT
    spare_code,
    name,
    COALESCE(description, '') AS description,
    COALESCE(part_type, '') AS part_type,
    COALESCE(status, '') AS status,
    trim_scale(price)::TEXT AS price,
    quantity,
    COALESCE(cms_updated_at, '') AS cms_updated_at
FROM spares_catalog
WHERE is_active = TRUE
ORDER BY spare_code;
```

---

## Запуск и развертывание

### 1. Настройка переменных окружения

Скопируйте шаблон конфигурации `.env.example` в `.env`:
```bash
cp .env.example .env
```

Заполните параметры доступа к базе данных и учётные данные студента:
```ini
POSTGRES_USER=integration_user
POSTGRES_PASSWORD=your_password
POSTGRES_DB=integration_db
N8N_ENCRYPTION_KEY=your_encryption_key

STUDENT_ID=25
STUDENT_USERNAME=student25
STUDENT_PASSWORD=your_api_password
API_BASE_URL=http://92.255.174.57:8080
```

### 2. Запуск контейнеров

```bash
docker compose up -d
```

Контейнеры:
- `integration_postgres`: PostgreSQL 16 (внутренний порт `5432`, внешний `5433`).
- `integration_n8n`: сервис оркестрации n8n (порт `5678`).

### 3. Настройка n8n

1. Откройте интерфейс n8n: `http://localhost:5678`.
2. Завершите первичную регистрацию пользователя (при первом входе).
3. В левом меню перейдите в **Workflows** -> **Import from File** и выберите `workflow.json`.
4. В разделе **Credentials** добавьте учетные данные:
   - **Postgres** (имя: `Postgres account` — это имя должно совпадать с именем, зашитым в `workflow.json`):
     - Host: `postgres`
     - Database: значение `POSTGRES_DB` из `.env`
     - User: значение `POSTGRES_USER` из `.env`
     - Password: значение `POSTGRES_PASSWORD` из `.env`
     - Port: `5432`
     - SSL: `disable`
   
   Если имя созданного credential отличается от `Postgres account`, откройте `workflow.json` и замените имя в блоках `Синхронизация с БД` и `Выборка актуальных деталей`.
4. В разделе **Credentials** добавьте учетные данные:
   - **Postgres** (имя: `Postgres account` — это имя должно совпадать с именем, зашитым в `workflow.json`):
     - Host: `postgres`
     - Database: значение `POSTGRES_DB` из `.env`
     - User: значение `POSTGRES_USER` из `.env`
     - Password: значение `POSTGRES_PASSWORD` из `.env`
     - Port: `5432`
     - SSL: `disable`
   
   Если имя созданного credential отличается от `Postgres account`, откройте `workflow.json` и замените имя в блоках `Синхронизация с БД` и `Выборка актуальных деталей`.
5. В разделе **Credentials** добавьте учетные данные:
   - **Basic Auth** (имя: `CMS Basic Auth` — это имя должно совпадать с именем, зашитым в `workflow.json`):
     - User: значение `STUDENT_USERNAME` из `.env`
     - Password: значение `STUDENT_PASSWORD` из `.env`
   
   Если имя созданного credential отличается от `CMS Basic Auth`, откройте `workflow.json` и замените имя в блоке `Загрузка деталей из CMS`.
6. Активируйте Workflow тумблером в правом верхнем углу (для автоматического запуска раз в 6 часов) или выполните ручной запуск по кнопке **Test workflow**.

---

## Проверка результатов

Проверить текущий статус синхронизации и оценку можно прямым запросом:
```bash
curl -X GET http://92.255.174.57:8080/students/25/results
```
