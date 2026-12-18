-- Индексы под медленные запросы

-- Запрос 1: найти операцию по её описанию (равенство по одной колонке)
CREATE INDEX operations_description_idx ON operations (description);

-- Запрос 2: платежи счёта за месяц. Составной индекс: «=» (account_id, kind), диапазон (created_at).
-- Он же служит индексом внешнего ключа operations.account_id, потому что начинается с этой колонки.
CREATE INDEX operations_account_kind_date_idx ON operations (account_id, kind, created_at);

-- Запрос 3: все операции за один день (диапазон по одной колонке)
CREATE INDEX operations_created_at_idx ON operations (created_at);


-- Индексы на внешних ключах

-- operations.account_id покрыт составным индексом выше
CREATE INDEX operations_card_idx        ON operations (card_id);
CREATE INDEX account_holders_account_idx ON account_holders (account_id);
CREATE INDEX cards_account_idx          ON cards (account_id);
CREATE INDEX cards_client_idx           ON cards (client_id);
CREATE INDEX credits_client_idx         ON credits (client_id);
CREATE INDEX credits_account_idx        ON credits (account_id);


-- Частичный индекс: крупные операции от 99 000
CREATE INDEX operations_big_amount_idx ON operations (amount) WHERE amount >= 99000;

-- Покрывающий индекс: сумма читается из индекса, в таблицу заходить не нужно
CREATE INDEX operations_kind_date_amount_idx ON operations (kind, created_at) INCLUDE (amount);


-- GIN
CREATE INDEX operations_description_fts_idx
    ON operations USING gin (to_tsvector('russian', description));


VACUUM ANALYZE operations;