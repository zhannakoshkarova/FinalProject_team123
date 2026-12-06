
--Scenario successful payment for the debt


--Step 1 Searching for first premissess who did not pay
DROP TABLE IF EXISTS pick;
CREATE TEMP TABLE pick AS
SELECT s.premises_id, s.billing_month, SUM(s.assessed_amount) AS total
FROM assessment s
WHERE NOT EXISTS (SELECT 1 FROM payment p
                  WHERE p.premises_id = s.premises_id
                    AND date_trunc('month', p.payment_date)::date = s.billing_month)
GROUP BY s.premises_id, s.billing_month
ORDER BY s.billing_month, s.premises_id
LIMIT 1;

--Step 2 paying the debt
WITH new_pay AS (
  INSERT INTO payment (premises_id, payer_id, payment_date, amount,
                       payment_channel, external_reference, recorded_by)
  SELECT premises_id,
         (SELECT r.payer_id
          FROM premises_responsibility r
          WHERE r.premises_id = pick.premises_id AND r.valid_to IS NULL),
         billing_month + 10, total,
         'bank_transfer', 'DEMO-0001', 'demo_user'
  FROM pick
  RETURNING payment_id, premises_id
)
INSERT INTO payment_allocation (payment_id, assessment_id, allocated_amount, allocated_by)
SELECT np.payment_id, s.assessment_id, s.assessed_amount, 'demo_user'
FROM new_pay np JOIN pick ON TRUE
JOIN assessment s ON s.premises_id = np.premises_id
                 AND s.billing_month = pick.billing_month;



--Step 3 checking if the debt is paid
SELECT r.rule_code,
       s.assessed_amount AS due,
       COALESCE(SUM(a.allocated_amount), 0) AS paid
FROM assessment s
JOIN contribution_rule r ON r.rule_id = s.rule_id
JOIN pick ON pick.premises_id = s.premises_id AND pick.billing_month = s.billing_month
LEFT JOIN payment_allocation a ON a.assessment_id = s.assessment_id AND a.status = 'active'
GROUP BY r.rule_code, s.assessed_amount
ORDER BY r.rule_code;


--Alternative scenario paying for the debt that is already paid(in this case debt from the successful scenario)

--Step 4 shows that the payment is done(should be ran after successful scenario)
SELECT payment_id, premises_id, amount, payment_channel, external_reference
FROM payment WHERE external_reference = 'DEMO-0001'


INSERT INTO payment (premises_id, payer_id, payment_date, amount,
                     payment_channel, external_reference, recorded_by)
VALUES (5, 5, DATE '2022-01-11', 1160.00,
        'bank_transfer', 'DEMO-0001', 'demo_user');


--Step 5 Alternative scenario trying to pay a debt without payer(can be run on its own)
INSERT INTO payment (premises_id, payer_id, payer_name_raw, payment_date, amount,
                     payment_channel, external_reference, recorded_by)
VALUES (5, NULL, NULL, DATE '2022-01-11', 100.00,
        'bank_transfer', 'DEMO-ERR-1', 'demo_user');