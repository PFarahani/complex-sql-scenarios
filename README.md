![logo](xenlo_travel_logo.png)

# Advanced SQL Patterns for Online Travel Agencies (OTA)

A comprehensive reference repository for Data Engineers solving high-scale data problems in the online travel industry. This collection demonstrates production-grade SQL patterns for common OTA challenges including user journey analysis, inventory management, revenue recognition, churn prediction, and A/B test evaluation.

## Overview

This repository contains battle-tested SQL patterns organized by technical domain rather than business function. Each pattern includes:

- **Clear documentation** explaining the business context and use case
- **Production-ready code** targeting PostgreSQL, ClickHouse, or Trino
- **Schema references** using the standardized Xenlo Travel Travel data model
- **Complexity ratings** to help you find the right pattern for your skill level

## Technology Stack

| Technology | Primary Use Cases |
|------------|-------------------|
| **PostgreSQL** <img src="https://upload.wikimedia.org/wikipedia/commons/2/29/Postgresql_elephant.svg" height="20" alt="PostgreSQL"/> | Transactional ETL, Complex joins, Stored procedures |
| **ClickHouse** <img src="https://raw.githubusercontent.com/ClickHouse/ClickHouse/refs/heads/master/docker/server/README.src/logo.svg" height="15" alt="ClickHouse"/> | Real-time analytics, Funnel analysis, High-cardinality aggregations |
| **Trino** <img src="https://raw.githubusercontent.com/trinodb/trino/refs/heads/master/.idea/icon.png" height="20" alt="Trino"/> / **Hive** <img src="https://upload.wikimedia.org/wikipedia/commons/b/bb/Apache_Hive_logo.svg" height="20" alt="Hive"/> | Data lake queries, Cross-system joins, Historical analysis |

## Repository Structure

```
SQL_Patterns_OTA/
├── 01_Advanced_Sequences_and_Funnels/   # User journeys, step-timing, retention
├── 02_Complex_ETL_Pipelines/            # Materialized views, table swaps, error handling
├── 03_Financial_Reconciliation/         # Tax calculation, commission forecasting, ledger checks
├── 04_Real_Time_Analytics/              # ClickHouse optimizations, dashboard backends
└── 05_Supply_and_Inventory/             # Availability gaps, competitive pricing logic
```

## Pattern Categories

### 1. Advanced Sequences and Funnels

Patterns for tracking user behavior across multi-step booking flows.

| File | Description | Key Techniques |
|------|-------------|----------------|
| `01_payment_gateway_ab_test_analysis.sql` | Multi-variant A/B test analysis for payment markup pricing | Nested CTEs, Window Functions, Cross Joins |
| `02_user_repurchase_after_cancellation.sql` | Customer loyalty after cancellations | LAG window function, Self-referential analysis |
| `03_user_journey_step_duration.sql` | Funnel step timing analysis | Session reconstruction, Duration calculation |
| `04_hotel_booking_funnel_analysis.sql` | Complete booking funnel tracking | CASE mapping, Funnel stage ordering |
| `05_user_retention_cohort_analysis.sql` | Retention and repeat purchase patterns | FILTER clause, Cohort analysis |

### 2. Complex ETL Pipelines

Production-grade ETL patterns with error handling and atomic operations.

| File | Description | Key Techniques |
|------|-------------|----------------|
| `01_channel_cannibalization_etl.sql` | Channel attribution with cannibalization metrics | Multi-table aggregation, ETL function pattern |
| `02_flight_segment_etl.sql` | Route segmentation for financial reporting | Table swap pattern, Inbound/outbound separation |
| `03_city_resolution_materialized_view.sql` | Data quality resolution using window functions | Materialized Views, Missing data imputation |
| `04_ab_test_segmentation_etl.sql` | Experiment analysis with user segmentation | First-time vs returning user split |

### 3. Financial Reconciliation

Patterns for revenue tracking, compliance, and financial reporting.

| File | Description | Key Techniques |
|------|-------------|----------------|
| `01_agency_compliance_kpi_monitoring.sql` | Compliance rate tracking with rolling averages | Series generation, 14-day rolling window |
| `02_tax_integration_monitoring.sql` | Tax API integration status monitoring | JSON parsing, Error analysis |
| `03_b2b_target_tracking_kpi.sql` | Tiered KPI calculations for B2B accounts | Dynamic weight calculation, Tiered multipliers |
| `04_revenue_commission_forecasting.sql` | Revenue forecasting with seasonality | Holiday integration, Commission modeling |
| `05_cross_vertical_b2b_performance.sql` | Multi-vertical account analysis | FULL OUTER JOIN, Cross-product aggregation |

### 4. Real-Time Analytics

Patterns optimized for dashboard backends and real-time monitoring.

| File | Description | Key Techniques |
|------|-------------|----------------|
| `01_data_lake_funnel_analysis.sql` | Multi-stage funnel reconstruction | Partitioned joins, Cross-system queries |
| `02_bi_platform_usage_analytics.sql` | BI tool usage audit and optimization | Self-joins, Activity tracking |
| `03_platform_user_growth_analysis.sql` | Cross-vertical user growth metrics | Multi-vertical UNION, YoY comparison |

### 5. Supply and Inventory

Patterns for inventory management and partner performance.

| File | Description | Key Techniques |
|------|-------------|----------------|
| `01_regional_performance_dashboard.sql` | Multi-source aggregation for regional metrics | Multi-CTE ETL, Price competitiveness |
| `02_room_availability_sla_analysis.sql` | Availability SLA with calendar integration | Calendar joins, Occupancy calculations |
| `03_partner_incentive_scoring.sql` | Multiplicative scoring for incentive programs | Series generation, Multiplicative KPIs |
| `04_request_booking_performance.sql` | Non-instant booking funnel analysis | Event timing, Process performance |

## Schema Reference: Xenlo Travel Travel

All queries in this repository use a standardized OTA schema. See [`schema_design.md`](schema_design.md) for complete table definitions.

### Core Tables

| Table | Description |
|-------|-------------|
| `fact_bookings` | Central transaction table for all booking types |
| `dim_users` | Customer dimension with demographics and preferences |
| `dim_hotels` | Hotel/property dimension with attributes |
| `log_search_events` | User tracking events from web/mobile |
| `fact_ledger` | Financial transactions and reconciliation records |

### Supporting Tables

| Table | Description |
|-------|-------------|
| `dim_booking_markers` | Date-based filtering for incremental processing |
| `dim_booking_events` | Booking state transitions and timestamps |
| `dim_holidays` | Holiday calendar for seasonality analysis |
| `dim_calendar` | Calendar dimension with weekday/quarter info |
| `etl_audit_log` | ETL execution logging |

## SQL Features Demonstrated

### Query Patterns
- Common Table Expressions (CTEs) including recursive CTEs
- Window Functions (LAG, LEAD, FIRST_VALUE, ROW_NUMBER, SUM OVER)
- Advanced aggregations with FILTER clause
- JSON data parsing and manipulation
- Series generation for date ranges
- Cross-database querying (dblink, foreign data wrappers)

### ETL Patterns
- Table swap pattern (create temp → drop old → rename)
- Incremental loading with materialized views
- Error handling with exception blocks
- Audit logging to result tables
- Atomic operations with transaction control

### Business Logic
- Funnel conversion analysis
- A/B test statistical comparison
- KPI calculation with tiered multipliers
- Cohort and retention analysis
- Channel attribution and cannibalization

## Getting Started

1. Review the [`schema_design.md`](schema_design.md) to understand the data model
2. Browse patterns by category based on your use case
3. Adapt the queries to your specific schema and business rules
4. Consider the performance characteristics for your data volume

## Contributing

Contributions are welcome! When submitting new patterns:

1. Follow the existing file naming convention
2. Include comprehensive header comments with:
   - Pattern description
   - Business context
   - Schema dependencies
   - Complexity rating
3. Use the Xenlo Travel schema naming convention
4. Test queries for syntax validity

## License

This repository is provided as an educational resource. Feel free to adapt these patterns for your own OTA data engineering needs.

---

*A reference collection of SQL design patterns for the Online Travel Agency industry.*
