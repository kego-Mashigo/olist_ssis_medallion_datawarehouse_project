USE [master];
GO

IF DB_ID(N'olist_dwh') IS NULL
    EXEC(N'CREATE DATABASE [olist_dwh];');
GO
