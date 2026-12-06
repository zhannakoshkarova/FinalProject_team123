--Q1 which apartments have outstanding debt, ranked from the largest
--row = one apartment: number of unpaid assessments and total outstanding
SELECT p.apartment_number,
       count(*) FILTER (WHERE s.outstanding > 0) AS unpaid_assessments,
       sum(s.outstanding)                        AS total_debt
FROM premises p
JOIN (
    SELECT a.assessment_id, a.premises_id,
           a.assessed_amount
             - COALESCE(sum(pa.allocated_amount) FILTER (WHERE pa.status = 'active'), 0)
             AS outstanding
    FROM assessment a
    LEFT JOIN payment_allocation pa
        ON pa.assessment_id = a.assessment_id AND pa.status = 'active'
    WHERE a.billing_month <= DATE '2026-12-01'
    GROUP BY a.assessment_id
) s ON s.premises_id = p.premises_id
GROUP BY p.apartment_number
HAVING sum(s.outstanding) > 0
ORDER BY total_debt DESC, p.apartment_number;

--Q2 all assessments for a period of time
--row = one assessment: apartment, month, purpose, amount
SELECT a.billing_month, p.apartment_number, r.rule_code, r.purpose, a.assessed_amount
FROM assessment a
JOIN premises p          ON p.premises_id = a.premises_id
JOIN contribution_rule r ON r.rule_id = a.rule_id
WHERE a.billing_month BETWEEN DATE '2026-01-01' AND DATE '2026-03-01'
ORDER BY a.billing_month, p.apartment_number, r.rule_code;

--Q3 statement for one apartment
--row = one assessment of that apartment: assessed, allocated, outstanding
SELECT a.billing_month, r.purpose, a.assessed_amount,
       COALESCE(sum(pa.allocated_amount) FILTER (WHERE pa.status = 'active'), 0) AS allocated,
       a.assessed_amount
         - COALESCE(sum(pa.allocated_amount) FILTER (WHERE pa.status = 'active'), 0) AS outstanding
FROM premises p
JOIN assessment a        ON a.premises_id = p.premises_id
JOIN contribution_rule r ON r.rule_id = a.rule_id
LEFT JOIN payment_allocation pa
  ON pa.assessment_id = a.assessment_id AND pa.status = 'active'
WHERE p.apartment_number = '14'
GROUP BY a.assessment_id, a.billing_month, r.purpose, a.assessed_amount
ORDER BY a.billing_month, r.purpose;

--Q4 which contribution rules collected the most money in a period
--row = one rule_code: how many allocations hit it and total money allocated to it
SELECT r.rule_code,
       r.purpose,
       count(*)                  AS allocations,
       sum(pa.allocated_amount)  AS collected
FROM payment_allocation pa
JOIN payment pay         ON pay.payment_id = pa.payment_id
JOIN assessment a        ON a.assessment_id = pa.assessment_id
JOIN contribution_rule r ON r.rule_id = a.rule_id
WHERE pa.status = 'active'
  AND pay.payment_date BETWEEN DATE '2026-01-01' AND DATE '2026-03-31'
GROUP BY r.rule_code, r.purpose
ORDER BY collected DESC
LIMIT 5;

--Q5 collection rate per billing month
--row = one billing month: total assessed, total actively allocated, and the share collected
SELECT a.billing_month,
       sum(a.assessed_amount)                           AS assessed,
       COALESCE(sum(al.allocated), 0)                   AS allocated,
       round(100 * COALESCE(sum(al.allocated), 0)
             / sum(a.assessed_amount), 1)               AS collected_pct
FROM assessment a
LEFT JOIN (
    SELECT assessment_id, sum(allocated_amount) AS allocated
    FROM payment_allocation
    WHERE status = 'active'
    GROUP BY assessment_id
) al ON al.assessment_id = a.assessment_id
WHERE a.billing_month BETWEEN DATE '2026-01-01' AND DATE '2026-12-01'
GROUP BY a.billing_month
ORDER BY a.billing_month;

