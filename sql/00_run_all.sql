-- Запуск всего проекта: psql -d bookstore -f sql/00_run_all.sql
-- (запускать из корня репозитория)
\echo '=== 1. DDL ==='
\i sql/01_ddl.sql
\echo '=== 2. Тестовые данные ==='
\i sql/02_seed.sql
\echo '=== 3. Запрос с CTE ==='
\i sql/03_cte_query.sql
\echo '=== 4. Запрос с JOIN ==='
\i sql/04_join_query.sql
\echo '=== 5. Оконные функции ==='
\i sql/05_window_query.sql
\echo '=== 6. EXPLAIN ANALYZE и оптимизация ==='
\i sql/06_explain_analyze.sql
\echo '=== 7. Схема «звезда» ==='
\i sql/07_star_schema.sql
