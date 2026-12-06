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

How Index Experiments were done:
1. Built database with ./run.sh
2. Dropped the experiment indexes
3. For each query: Ran EXPLAIN(ANALYZE, BUFFERS) + query twice, kept second in docs/plans/qn_before.txt
4. Recorded checksum from inspect.sql
5. Ran indexes.sql(already has ANALYZE)
6. Ran the same EXPLAIN + query twice and recorded second in docs/plans/qn_after.txt
7. Recorded checksums and compared with previous ones.

scenarios.sql - should be run using query tool after the database is generated, following the steps written in comments one by one:
1. Run step 1 to search for unpaid debts
2. Run step 2 to pay the debt 
3. Run step 3 to check if the debt is paid
4. Run first alternative scenario right after the the successful one to check if we can pay twice
5.  Run second alternative scenario to check if we can pay without adding payer's name 

transaction.sql  scenarios.sql - should be run using query tool after the database is generated, following the steps written in comments one by one:
1. Run the step 0 to find first three generated successful payments
2. Run the step 1 transaiction to change the apartment that was paid for
3. Run step 2 to make an unsuccessful transaction to do a rollback on it

concurrent_users.sql - should be run using query tool after the database is generated, following the steps written in comments one by one.
Open two Query Tool tabs on the osbb database and call them A and B. Run every block on its own, in the order of the step numbers.The two tabs have to take turns. If a tab shows an error, run ROLLBACK; in it before continuing. Before repeating a part, run its step 0 (1.0 or 2.0) again.

Part 1: the problem (no protection)

| # | Tab | Step in the file | Expected result |
|---|---|---|---|
| 1 | A (once) | 1.0 delete old test data, create payment DEMO-CONC-1 for 500.00 | INSERT 0 1 |
| 2 | A | 1.1 BEGIN and the remaining query | remaining = 500.00 |
| 3 | B | 1.2 BEGIN and the remaining query | remaining = 500.00 (B does not see A's work yet) |
| 4 | A | 1.3 INSERT allocation 400, accountant_A, OFFSET 0 | INSERT 0 1 |
| 5 | A | 1.4 COMMIT | COMMIT |
| 6 | B | 1.5 INSERT allocation 400, accountant_B, OFFSET 1 | INSERT 0 1 |
| 7 | B | 1.6 COMMIT | COMMIT |
| 8 | any | 1.7 result query | payment_amount 500.00, total_allocated 800.00 (the rule is broken) |

Part 2: with protection (FOR UPDATE and a remaining-amount check)

| # | Tab | Step in the file | Expected result |
|---|---|---|---|
| 1 | A (once) | 2.0 delete old test data, create the payment again | INSERT 0 1 |
| 2 | A | 2.1 BEGIN | BEGIN |
| 3 | A | 2.2 SELECT ... FOR UPDATE (locks the payment row) | one row returned |
| 4 | A | 2.3 remaining query | remaining = 500.00 |
| 5 | A | 2.4 guarded INSERT (OFFSET 0, accountant_A) | INSERT 0 1 |
| 6 | B | 2.5 BEGIN | BEGIN |
| 7 | B | 2.6 SELECT ... FOR UPDATE | B waits, the tab looks frozen |
| 8 | A | 2.7 COMMIT | COMMIT, B continues at once |
| 9 | B | 2.8 remaining query | remaining = 100.00 |
| 10 | B | 2.9 guarded INSERT (OFFSET 1, accountant_B) | INSERT 0 0 (refused, 100 < 400) |
| 11 | B | 2.10 COMMIT | COMMIT |
| 12 | any | 2.11 result query | payment_amount 500.00, total_allocated 400.00 (the rule holds) |

