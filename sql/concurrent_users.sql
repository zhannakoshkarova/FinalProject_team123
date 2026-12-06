--Part 1 the issue

--Step 0 (on both transactions)  making test payment
DELETE FROM payment_allocation
WHERE payment_id IN (SELECT payment_id FROM payment WHERE external_reference = 'DEMO-CONC-1');
DELETE FROM payment WHERE external_reference = 'DEMO-CONC-1';

INSERT INTO payment (premises_id, payer_id, payment_date, amount,
                     payment_channel, external_reference, recorded_by)
VALUES (5, 5, DATE '2022-01-11', 500.00, 'bank_transfer', 'DEMO-CONC-1', 'demo_user');


--Step 1(on both ones)startning tansaction
BEGIN;
--checking the amount left to pay
SELECT p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                            WHERE payment_id = p.payment_id AND status = 'active'), 0) AS remaining
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';

--paying the debt Step 2 (one the first one first and the on the second one)
INSERT INTO payment_allocation (payment_id, assessment_id, allocated_amount, allocated_by)
SELECT p.payment_id,
       (SELECT assessment_id FROM assessment
        WHERE premises_id = 5 AND billing_month = DATE '2022-01-01'
        ORDER BY assessment_id LIMIT 1 OFFSET 0),
       400, 'accountant_A'
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';
--commiting transaction
COMMIT;



--if this is done in order we would have a negative amount to pay which means this is a problem for our system


--Part 2 without issue(protection mechanism)
--Step 0.1 the same value created
DELETE FROM payment_allocation
WHERE payment_id IN (SELECT payment_id FROM payment WHERE external_reference = 'DEMO-CONC-1');
DELETE FROM payment WHERE external_reference = 'DEMO-CONC-1';

INSERT INTO payment (premises_id, payer_id, payment_date, amount,
                     payment_channel, external_reference, recorded_by)
VALUES (5, 5, DATE '2022-01-11', 500.00, 'bank_transfer', 'DEMO-CONC-1', 'demo_user');


--Step 1.1 start transaction but with for update which does not allow concurrent transactions
--Should be run first on first and the on second
BEGIN;
SELECT payment_id FROM payment WHERE external_reference = 'DEMO-CONC-1' FOR UPDATE;
SELECT p.amount - COALESCE((SELECT SUM(allocated_amount) FROM payment_allocation
                            WHERE payment_id = p.payment_id AND status = 'active'), 0) AS remaining
FROM payment p WHERE p.external_reference = 'DEMO-CONC-1';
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


COMMIT;
--Step 2.1 checking the result(does not metter where is run)
SELECT p.amount AS payment_amount,
       COALESCE(SUM(a.allocated_amount), 0) AS total_allocated
FROM payment p
LEFT JOIN payment_allocation a ON a.payment_id = p.payment_id AND a.status = 'active'
WHERE p.external_reference = 'DEMO-CONC-1'
GROUP BY p.amount;
