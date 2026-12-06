-- 1 rule 
-- 

INSERT INTO payment (premises_id, payer_id, payment_date, amount, payment_channel, external_reference, recorded_by)
SELECT 2, 2, DATE '2026-01-15', 500.00, payment_channel, external_reference, 'test_user'
FROM payment LIMIT 1;

-- 2 rule
--

UPDATE payment_allocation
SET status = 'reversed'
WHERE allocation_id = (SELECT allocation_id FROM payment_allocation WHERE status = 'active' LIMIT 1);

-- 3 rule
--

INSERT INTO premises_responsibility (premises_id, payer_id, role, valid_from, valid_to)
VALUES (1, 2, 'owner', DATE '2026-01-01', NULL);