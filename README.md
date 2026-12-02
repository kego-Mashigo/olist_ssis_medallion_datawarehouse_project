# Olist E-commerce Data Warehouse

![Olist e-commerce banner with a storefront, bar chart, and line graph](./Docs/olist-ecommerce-banner.png)

[![Architecture diagram](https://gitdiagram.com/diagram-badge.svg)](https://gitdiagram.com/kego-mashigo/retail-store-etl-pipeline?utm_source=readme&utm_medium=badge)

## Project Overview

[![Architecture diagram](https://gitdiagram.com/diagram-badge.svg)](https://gitdiagram.com/kego-mashigo/retail-store-etl-pipeline?utm_source=readme&utm_medium=badge)

## Project Overview

This project builds an end-to-end data warehouse for the Olist e-commerce dataset using **SQL Server**, **SQL Server Integration Services (SSIS)**, and the **Medallion Architecture (Bronze → Silver → Gold)**. The pipeline transforms nine source CSV files into a reporting model for analysing sales, delivery performance, and customer satisfaction.

The dataset covers approximately 100,000 orders placed between 2016 and 2018. Olist connects small merchants with customers through the Olist Store. Sellers fulfil orders through logistics partners, and customers receive a satisfaction survey after delivery or once the estimated delivery date has passed.

[View the Olist dataset on Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

## Business Problem

Sales, delivery, and customer review data are spread across multiple files, making it difficult to report on these areas consistently. The files also record different levels of detail. A single order can have multiple items and multiple payments, so joining both tables directly on `order_id` can multiply rows and inflate sales and payment totals. Missing values, inconsistent formats, and dates and amounts stored as text also need to be addressed before the data can support reliable reporting.

## Project Goal

Create a single reporting source that preserves the original data, applies consistent validation rules, and models sales, payments, and reviews at their appropriate levels of detail. Use row-count reconciliation and data quality checks to verify the pipeline, then demonstrate the warehouse with SQL queries that answer business questions.

## Pipeline and Deliverables

| Phase | What it delivers |
| --- | --- |
| **Bronze · Ingest source data** | Loads all nine CSV files into SQL Server, preserves source values, and records batch and source-file metadata. Reconciles the loaded row counts against the CSV record counts. |
| **Silver · Clean and validate** | Converts dates and amounts to appropriate data types, standardises values, keeps the latest record for duplicate review IDs, and logs rejected records for investigation. |
| **Gold · Model for reporting** | Builds a star schema with separate fact tables for sales, payments, and reviews. Each fact table has a defined grain of one row per order item, payment line, or review, respectively. |
| **Orchestration and data quality** | Runs the ETL stages through a master SSIS package, records batch status and load counts, and checks that staged fact row counts match their Silver sources before publishing to Gold. |
| **Analytics and documentation** | Uses SQL queries to answer questions about sales, deliveries, and customer satisfaction. Documents the architecture, data flows, and star schema using draw.io and Mermaid. |



