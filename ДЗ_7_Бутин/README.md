# Домашнее задание №7. Управление памятью, I/O и перекосы индексов

Комплект материалов для выполнения и сдачи ДЗ №7 по PostgreSQL (БД `demo`, схема `bookings`, контейнер `pg16_check`).

## Обозначение файлов

* `dz_seminar_7-v2.sql` — основной SQL-скрипт с запросами разделов **1–5**, замерами `EXPLAIN (ANALYZE, BUFFERS)`, прогревом кэша (`pg_prewarm`), тестами `work_mem`, синтетической таблицей `test_skew` и диагностикой `pg_stat_statements`.
* `seminar7_setup.sh` — скрипт подготовки окружения и загрузки дампа.
* `README.md` — инструкция по запуску, описание ожидаемых выводов и чек-лист перед сдачей.

## Как запустить

### Через `psql` в контейнере

```bash
MSYS_NO_PATHCONV=1 docker exec -i pg16_check psql -U postgres -d demo -f - < dz_seminar_7-v2.sql > dz_seminar_7_output.txt
```

### В DBeaver / VS Code

1. Откройте `dz_seminar_7-v2.sql`.
2. При необходимости удалите строку `\timing on` (она предназначена для клиента `psql`).
3. Выполняйте блоки по очереди и сохраняйте скриншоты результатов и планов `EXPLAIN (ANALYZE, BUFFERS)`.

## Что приложить и пояснить в отчёте

1. **Pre-flight Checklist:** результат запроса к `pg_stat_user_tables` по `flights` (`last_analyze`, `last_autoanalyze`, `n_mod_since_analyze`) и вывод о том, требуется ли `ANALYZE`.
2. **Анализ кэша и прогрев:** два плана `EXPLAIN (ANALYZE, BUFFERS)` — до прогрева (больше `read`) и после `pg_prewarm` (больше `hit`), плюс краткое объяснение изменений плана и времени.
3. **Исследование `work_mem`:** два плана сортировки `ticket_flights` — до и после `SET work_mem = '256MB'`, фиксация исчезновения внешнего слияния на диске (`Disk` / `temp_blks_written`) и влияния на скорость.
4. **Сравнение индексов:** размеры `idx_test_skew_btree` и `idx_test_skew_brin`. Поясните, почему `BRIN` компактнее (хранит сводки диапазонов блоков вместо указателей на каждую строку), когда выбирать `B-Tree` (точечный OLTP-поиск по `id`), когда `BRIN` (большие диапазоны/логи), а также как помогают `fillfactor` и партиционирование.
5. **Диагностика `pg_stat_statements`:** вывод топа запросов (`calls`, `total_ms`, `avg_ms`, `shared_blks_read`, `temp_blks_written`) и вывод об эффективности.