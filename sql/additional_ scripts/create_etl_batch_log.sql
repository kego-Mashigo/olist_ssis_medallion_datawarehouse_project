USE olist_dwh;
GO

IF OBJECT_ID(N'etl.batch_log', N'U') IS NULL
BEGIN
    CREATE TABLE etl.batch_log
    (
        batch_id INT IDENTITY(1,1) NOT NULL,
        start_ts DATETIME2 NOT NULL
            DEFAULT SYSDATETIME(),
        end_ts DATETIME2 NULL,
        status NVARCHAR(20) NOT NULL
            DEFAULT 'RUNNING',

        CONSTRAINT PK_etl_batch_log
            PRIMARY KEY (batch_id),

        CONSTRAINT CK_etl_batch_status
            CHECK (status IN
            ('RUNNING', 'SUCCESS', 'FAILED'))
    );
END;
GO