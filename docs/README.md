Team: team123
Practical group: 1
Database version: PostgreSQL 16.16 (Debian 16.16-1.pgdg13+1) on aarch64-unknown-linux-gnu, compiled by gcc (Debian 14.2.0-19) 14.2.0, 64-bit


Setup Guide (run from root repo):
1. docker compose up -d
2. chmod +x run.sh
3. ./run.sh (executes all .sql files listed below in order)

run.sh breakdown:
1. reset.sql: empty schema
2. schema.sql: tables and constraints
3. data_generator.sql: loads 90000 assessments, 16600 payments and 77900 allocations
4. queries.sql: runs 5 business queries
5. indexes.sql: creates the kept indexes
6. inspect.sql: row counts, checksums and index sizes
7. DEMOS part for scenarios.sql, transaction.sql, concurrent_users.sql

How Index Experiments were done:
1. Built database with ./run.sh
2. Dropped the experiment indexes
3. For each query: Ran EXPLAIN(ANALYZE, BUFFERS) + query twice, kept second in docs/plans/qn_before.txt
4. Recorded checksum from inspect.sql
5. Ran indexes.sql(already has ANALYZE)
6. Ran the same EXPLAIN + query twice and recorded second in docs/plans/qn_after.txt
7. Recorded checksums and compared with previous ones.
