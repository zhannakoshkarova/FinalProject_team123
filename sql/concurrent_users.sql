

-- PART 1: the problem (no protection)

-- [Tab A, once] Step 1.0: create the test payment 
DELETE FROM payment_allocation
WHERE payment_id IN (SELECT payment_id FROM payment WHERE external_reference = 'DEMO-CONC-1');
DELETE FROM payment WHERE external_reference = 'DEMO-CONC-1';

INSERT INTO payment (premises_id, payer_id, payment_date, amount,
                     payment_channel, external_reference, recorded_by)
VALUES (5, 5, DATE '2022-01-11', 500.00, 'bank_transfer', 'DEMO-CONC-1', 'demo_user');


-- [Tab A] Step 1.1: start the transaction and look at the remaining amount (expected 500.00)
BEGIN;
SELECT p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                            WHERE payment_id = p.payment_id AND status = 'active'), 0) AS remaining
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';


-- [Tab B] Step 1.2: start the transaction and look at the remaining amount (still 500.00, A has not committed)
BEGIN;
SELECT p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                            WHERE payment_id = p.payment_id AND status = 'active'), 0) AS remaining
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';


-- [Tab A] Step 1.3: allocate 400 to the first assessment (expected INSERT 0 1)
INSERT INTO payment_allocation (payment_id, assessment_id, allocated_amount, allocated_by)
SELECT p.payment_id,
       (SELECT assessment_id FROM assessment
        WHERE premises_id = 5 AND billing_month = DATE '2022-01-01'
        ORDER BY assessment_id LIMIT 1 OFFSET 0),
       400, 'accountant_A'
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';

-- [Tab A] Step 1.4: commit
COMMIT;


-- [Tab B] Step 1.5: allocate 400 to the second assessment (expected INSERT 0 1, B acts on the old value 500)
INSERT INTO payment_allocation (payment_id, assessment_id, allocated_amount, allocated_by)
SELECT p.payment_id,
       (SELECT assessment_id FROM assessment
        WHERE premises_id = 5 AND billing_month = DATE '2022-01-01'
        ORDER BY assessment_id LIMIT 1 OFFSET 1),
       400, 'accountant_B'
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';

-- [Tab B] Step 1.6: commit
COMMIT;


-- [any tab] Step 1.7: check the result
SELECT p.amount AS payment_amount,
       COALESCE(SUM(a.allocated_amount), 0) AS total_allocated
FROM payment p
LEFT JOIN payment_allocation a ON a.payment_id = p.payment_id AND a.status = 'active'
WHERE p.external_reference = 'DEMO-CONC-1'
GROUP BY p.amount;


-- PART 2: with protection (FOR UPDATE + remaining-amount check)

-- [Tab A, once] Step 2.0: create the same test payment again (run in ONE tab only)
DELETE FROM payment_allocation
WHERE payment_id IN (SELECT payment_id FROM payment WHERE external_reference = 'DEMO-CONC-1');
DELETE FROM payment WHERE external_reference = 'DEMO-CONC-1';

INSERT INTO payment (premises_id, payer_id, payment_date, amount,
                     payment_channel, external_reference, recorded_by)
VALUES (5, 5, DATE '2022-01-11', 500.00, 'bank_transfer', 'DEMO-CONC-1', 'demo_user');


-- [Tab A] Step 2.1: start the transaction
BEGIN;

-- [Tab A] Step 2.2: lock the payment row (other transactions that lock it must wait)
SELECT payment_id FROM payment WHERE external_reference = 'DEMO-CONC-1' FOR UPDATE;

-- [Tab A] Step 2.3: remaining amount (expected 500.00)
SELECT p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                            WHERE payment_id = p.payment_id AND status = 'active'), 0) AS remaining
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';

-- [Tab A] Step 2.4: allocate 400 only if enough remains (expected INSERT 0 1)
INSERT INTO payment_allocation (payment_id, assessment_id, allocated_amount, allocated_by)
SELECT p.payment_id,
       (SELECT assessment_id FROM assessment
        WHERE premises_id = 5 AND billing_month = DATE '2022-01-01'
        ORDER BY assessment_id LIMIT 1 OFFSET 0),
       400, 'accountant_A'
FROM payment p
WHERE p.external_reference = 'DEMO-CONC-1'
  AND p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                           WHERE payment_id = p.payment_id AND status = 'active'), 0) >= 400;


-- [Tab B] Step 2.5: start the transaction
BEGIN;

-- [Tab B] Step 2.6: try to lock the payment row
SELECT payment_id FROM payment WHERE external_reference = 'DEMO-CONC-1' FOR UPDATE;


-- [Tab A] Step 2.7: commit (this releases the lock, B continues at once)
COMMIT;


-- [Tab B] Step 2.8: remaining amount (expected 100.00, B now sees A's committed allocation)
SELECT p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                            WHERE payment_id = p.payment_id AND status = 'active'), 0) AS remaining
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';

-- [Tab B] Step 2.9: allocate 400 only if enough remains (expected INSERT 0 0, refused: 100 < 400)
INSERT INTO payment_allocation (payment_id, assessment_id, allocated_amount, allocated_by)
SELECT p.payment_id,
       (SELECT assessment_id FROM assessment
        WHERE premises_id = 5 AND billing_month = DATE '2022-01-01'
        ORDER BY assessment_id LIMIT 1 OFFSET 1),
       400, 'accountant_B'
FROM payment p
WHERE p.external_reference = 'DEMO-CONC-1'
  AND p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                           WHERE payment_id = p.payment_id AND status = 'active'), 0) >= 400;

-- [Tab B] Step 2.10: commit
COMMIT;


-- [any tab] Step 2.11: check the result
SELECT p.amount AS payment_amount,
       COALESCE(SUM(a.allocated_amount), 0) AS total_allocated
FROM payment p
LEFT JOIN payment_allocation a ON a.payment_id = p.payment_id AND a.status = 'active'
WHERE p.external_reference = 'DEMO-CONC-1'
GROUP BY p.amount;
