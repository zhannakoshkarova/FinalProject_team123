
-- 1. Row counts
SELECT 'premises' AS table_name, count(*) AS row_count FROM premises
UNION ALL SELECT 'payer',                   count(*) FROM payer
UNION ALL SELECT 'premises_responsibility', count(*) FROM premises_responsibility
UNION ALL SELECT 'contribution_rule',       count(*) FROM contribution_rule
UNION ALL SELECT 'assessment',              count(*) FROM assessment
UNION ALL SELECT 'payment',                 count(*) FROM payment
UNION ALL SELECT 'payment_correction',      count(*) FROM payment_correction
UNION ALL SELECT 'payment_allocation',      count(*) FROM payment_allocation;

-- 2. Allocation status split (active vs reversed)
SELECT status, count(*) AS allocations, sum(allocated_amount) AS total
FROM payment_allocation GROUP BY status ORDER BY status;

-- 3. Integrity checks. Should return 0 rows

-- 3.1. Active allocations exceed the payment amount
SELECT p.payment_id, p.amount, sum(a.allocated_amount) AS allocated
FROM payment p
JOIN payment_allocation a ON a.payment_id = p.payment_id AND a.status = 'active'
GROUP BY p.payment_id, p.amount
HAVING sum(a.allocated_amount) > p.amount;

-- 3.2. Active allocations exceed the assessed amount
SELECT s.assessment_id, s.assessed_amount, sum(a.allocated_amount) AS allocated
FROM assessment s
JOIN payment_allocation a ON a.assessment_id = s.assessment_id AND a.status = 'active'
GROUP BY s.assessment_id, s.assessed_amount
HAVING sum(a.allocated_amount) > s.assessed_amount;

-- 4. Checksums for before/after index comparisons

-- Q2
SELECT count(*) AS rows, sum(assessed_amount) AS total
FROM assessment
WHERE billing_month BETWEEN DATE '2026-01-01' AND DATE '2026-03-01';

-- Q3
SELECT count(*) AS assessments,
       sum(s.assessed_amount) AS assessed,
       COALESCE(sum(al.allocated), 0) AS allocated,
       sum(s.assessed_amount) - COALESCE(sum(al.allocated), 0) AS outstanding
FROM premises p
JOIN assessment s ON s.premises_id = p.premises_id
LEFT JOIN (
    SELECT assessment_id, sum(allocated_amount) AS allocated
    FROM payment_allocation WHERE status = 'active' GROUP BY assessment_id
) al ON al.assessment_id = s.assessment_id
WHERE p.apartment_number = '14';

-- Q1
SELECT count(*) AS apartments_with_debt, sum(debt) AS total_debt
FROM (
    SELECT s.premises_id,
           sum(s.assessed_amount - COALESCE(al.allocated, 0)) AS debt
    FROM assessment s
    LEFT JOIN (
        SELECT assessment_id, sum(allocated_amount) AS allocated
        FROM payment_allocation WHERE status = 'active' GROUP BY assessment_id
    ) al ON al.assessment_id = s.assessment_id
    WHERE s.billing_month <= DATE '2026-12-01'
    GROUP BY s.premises_id
    HAVING sum(s.assessed_amount - COALESCE(al.allocated, 0)) > 0
) d;

-- Q5
SELECT sum(s.assessed_amount) AS assessed,
       COALESCE(sum(al.allocated), 0) AS allocated
FROM assessment s
LEFT JOIN (
    SELECT assessment_id, sum(allocated_amount) AS allocated
    FROM payment_allocation WHERE status = 'active' GROUP BY assessment_id
) al ON al.assessment_id = s.assessment_id
WHERE s.billing_month BETWEEN DATE '2026-01-01' AND DATE '2026-12-01';

-- 5. Indexes present and sizes
SELECT tablename, indexname, pg_size_pretty(pg_relation_size(indexname::regclass)) AS size
FROM pg_indexes
WHERE schemaname = 'public'
ORDER BY tablename, indexname;

SELECT pg_size_pretty(pg_relation_size('assessment'))         AS assessment_table,
       pg_size_pretty(pg_relation_size('payment_allocation')) AS allocation_table;