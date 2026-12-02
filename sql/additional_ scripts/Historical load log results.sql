USE olist_dwh;
GO

SELECT
    destination_table,
    COUNT(*) AS total_load_attempts,
    SUM(loaded_row_count) AS cumulative_rows_loaded,
    MAX(loaded_row_count) AS highest_load_count,
    MIN(log_ts) AS first_load_ts,
    MAX(log_ts) AS last_load_ts
FROM etl.load_log
GROUP BY destination_table
ORDER BY destination_table;