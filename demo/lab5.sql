-- 1. Сколько операций в главной таблице operations?
-- expect: true
SELECT count(*) >= 100000 AS enough_rows FROM operations;

-- 2. Запрос 1 ДО: найти операцию по описанию. Seq Scan
-- expect: plan seq
BEGIN;
DROP INDEX operations_description_idx;
EXPLAIN ANALYZE SELECT * FROM operations WHERE description = 'Операция №150000: перевод другу';
ROLLBACK;

-- 3. Запрос 1 ПОСЛЕ: operations_description_idx. Index Scan
-- expect: plan index
EXPLAIN ANALYZE SELECT * FROM operations WHERE description = 'Операция №150000: перевод другу';

-- 4. Запрос 2 ДО: платежи счёта 1 за июнь 2026. Seq Scan
-- expect: plan seq
BEGIN;
DROP INDEX operations_account_kind_date_idx;
DROP INDEX operations_created_at_idx;
DROP INDEX operations_kind_date_amount_idx;
EXPLAIN ANALYZE
SELECT id, amount, created_at FROM operations
WHERE account_id = 1 AND kind = 'payment' AND created_at >= '2026-06-01' AND created_at < '2026-07-01'
ORDER BY created_at;
ROLLBACK;

-- 5. Запрос 2 ПОСЛЕ (составной индекс (account_id, kind, created_at)): сначала «=», потом диапазон
-- expect: plan operations_account_kind_date_idx
EXPLAIN ANALYZE
SELECT id, amount, created_at FROM operations
WHERE account_id = 1 AND kind = 'payment' AND created_at >= '2026-06-01' AND created_at < '2026-07-01'
ORDER BY created_at;

-- 6. Запрос 3 ДО: все операции за 15 июня 2026. Seq Scan
-- expect: plan seq
BEGIN;
DROP INDEX operations_created_at_idx;
EXPLAIN ANALYZE
SELECT id, account_id, kind, amount FROM operations
WHERE created_at >= '2026-06-15' AND created_at < '2026-06-16';
ROLLBACK;

-- 7. Запрос 3 ПОСЛЕ: operations_created_at_idx. Index Scan
-- expect: plan index
EXPLAIN ANALYZE
SELECT id, account_id, kind, amount FROM operations
WHERE created_at >= '2026-06-15' AND created_at < '2026-06-16';

-- 8. Индекс есть, но не используется: условие с функцией над колонкой (created_at::date), индекс по created_at не подходит
-- expect: plan seq
EXPLAIN ANALYZE SELECT id FROM operations WHERE created_at::date = '2026-06-15';

-- 9. Индекс есть, но не используется: поиск по середине строки (индекс по description не подходит)
-- expect: plan seq
EXPLAIN ANALYZE SELECT id, description FROM operations WHERE description LIKE '%парковк%';

-- 10. Размеры: таблица operations и все её индексы
-- expect: rows 1
SELECT 
    pg_size_pretty(pg_table_size('operations')) AS table_size, -- вес самих данных
    pg_size_pretty(pg_indexes_size('operations')) AS indexes_size, -- суммарный вес всех индексов этой таблицы
    pg_size_pretty(pg_total_relation_size('operations')) AS total_size; -- полный объём, сумма предыдущих

-- 11. Размер каждого индекса операций, от большего к меньшему
-- expect: rows >= 8
SELECT indexrelname AS index_name, pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes
WHERE relname = 'operations'
ORDER BY pg_relation_size(indexrelid) DESC;

-- 12. Вставка 50 000 строк в пустую копию таблицы со всеми индексами operations
-- expect: ok
BEGIN;
CREATE TEMP TABLE ops_with_indexes (LIKE operations INCLUDING INDEXES);
EXPLAIN ANALYZE
INSERT INTO ops_with_indexes (id, account_id, kind, amount, description, created_at)
SELECT g, 1 + g % 14, 'deposit', 100 + g % 1000, 'оплата такси', timestamptz '2026-01-01' + g * interval '10 seconds'
FROM generate_series(1, 50000) AS g;
ROLLBACK;

-- 13. Та же вставка в копию без индексов
-- expect: ok
BEGIN;
CREATE TEMP TABLE ops_no_indexes (LIKE operations);
EXPLAIN ANALYZE
INSERT INTO ops_no_indexes (id, account_id, kind, amount, description, created_at)
SELECT g, 1 + g % 14, 'deposit', 100 + g % 1000, 'оплата такси', timestamptz '2026-01-01' + g * interval '10 seconds'
FROM generate_series(1, 50000) AS g;
ROLLBACK;

------------------------

-- 14. Частичный индекс operations_big_amount_idx (WHERE amount >= 99000)
-- expect: plan operations_big_amount_idx
EXPLAIN ANALYZE SELECT id, account_id, amount, created_at FROM operations WHERE amount >= 99500;

-- 15. Покрывающий индекс (kind, created_at) INCLUDE (amount): сумма читается из индекса
-- expect: plan only
EXPLAIN ANALYZE
SELECT sum(amount) FROM operations
WHERE kind = 'payment' AND created_at >= '2026-06-01' AND created_at < '2026-06-08';

-- 16. Поиск слова «парковка» через GIN-индекс
-- expect: plan operations_description_fts_idx
EXPLAIN ANALYZE
SELECT id, description FROM operations
WHERE to_tsvector('russian', description) @@ plainto_tsquery('russian', 'парковка');

-- 17. Тот же поиск через LIKE. Seq Scan
-- expect: plan seq
EXPLAIN ANALYZE
SELECT id, description FROM operations
WHERE description LIKE '%парковк%';