SELECT setseed(0.5);
SET session_replication_role = replica;

INSERT INTO operations (account_id, card_id, kind, amount, description, created_at)
SELECT 
    account_id,
    NULL,
    kind,
    amount,
    'Операция №' || (100000 + row_number() OVER (ORDER BY created_at)) || ': ' || phrase,
    created_at
FROM (
    SELECT 
        1 + floor(random() * 14)::int AS account_id,
        (ARRAY['deposit', 'withdrawal', 'transfer_in', 'transfer_out', 'payment'])
            [1 + floor(random() * 5)::int]::operation_kind AS kind,
        round((10 + random() * 99990)::numeric, 2) AS amount,
        (ARRAY['покупка в магазине', 'оплата мобильной связи', 'перевод другу', 'оплата коммунальных услуг',
                'оплата интернета', 'снятие наличных', 'пополнение через банкомат', 'покупка в аптеке',
                'оплата такси', 'оплата парковки', 'возврат покупки', 'штраф ГИБДД'])
               [1 + floor(power(random(), 4) * 12)::int] AS phrase,
        timestamptz '2026-01-01' + random() * interval '333 days' AS created_at
    FROM generate_series(1, 100000)
) t
ORDER BY created_at;

RESET session_replication_role;

VACUUM ANALYZE operations;

REFRESH MATERIALIZED VIEW mv_monthly_report;