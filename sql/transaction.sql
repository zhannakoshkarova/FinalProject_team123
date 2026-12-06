--starting point is finding payments

--Step 0 trying to find the first three payements 
SELECT p.payment_id, p.premises_id, p.amount,
       (SELECT COUNT(*) FROM payment_allocation a
        WHERE a.payment_id = p.payment_id AND a.status = 'active') AS active_allocs
FROM payment p
WHERE EXISTS (SELECT * FROM payment_allocation a
              WHERE a.payment_id = p.payment_id AND a.status = 'active')
  AND NOT EXISTS (SELECT * FROM payment_correction c WHERE c.payment_id = p.payment_id)
ORDER BY p.payment_id
LIMIT 3;

--checking those payments details
SELECT p.payment_id, p.premises_id,
  (SELECT COUNT(*) FROM payment_allocation a WHERE a.payment_id = p.payment_id AND a.status = 'active')   AS active_allocs,
  (SELECT COUNT(*) FROM payment_allocation a WHERE a.payment_id = p.payment_id AND a.status = 'reversed') AS reversed_allocs,
  (SELECT COUNT(*) FROM payment_correction c WHERE c.payment_id = p.payment_id)                          AS corrections
FROM payment p
WHERE p.payment_id IN (2, 3)
ORDER BY p.payment_id;

--successful transaction


--Step 1 strarting the transaction

BEGIN;

--writing about payment correction
INSERT INTO payment_correction (payment_id, correction_type, old_premises_id,
                                new_premises_id, reason, performed_by)
VALUES (2, 'premises_reassignment', 1, 2,
        'Payment was posted to the wrong flat', 'demo_user');

-- reversing payment allocations, the payment goes to premise 2
UPDATE payment_allocation
SET status = 'reversed',
    reversed_by_correction_id = (SELECT correction_id FROM payment_correction
                                 WHERE payment_id = 2
                                 ORDER BY correction_id DESC LIMIT 1)
WHERE payment_id = 2 AND status = 'active';

--updating the payment so that premise 2 actually did it
UPDATE payment SET premises_id = 2 WHERE payment_id = 2;

COMMIT;




--Step 2 failed transaction 


--starting failing trasaction and using data finds from successful one
BEGIN;
--changing payment
INSERT INTO payment_correction (payment_id, correction_type, old_premises_id,
                                new_premises_id, reason, performed_by)
VALUES (3, 'premises_reassignment', 1, 2,
        'Payment was posted to the wrong flat', 'Vld');


--reversing payment allocation and making column
UPDATE payment_allocation
SET status = 'reversed',
    reversed_by_correction_id = (SELECT correction_id FROM payment_correction
                                 WHERE payment_id = 3
                                 ORDER BY correction_id DESC LIMIT 1)
WHERE payment_id = 3 AND status = 'active';
SELECT COUNT(*) FILTER (WHERE status = 'reversed') AS reversed_allocs
FROM payment_allocation WHERE payment_id = 3;

--an error because this apartment does not exist
UPDATE payment SET premises_id = 99999 WHERE payment_id = 3;

ROLLBACK;