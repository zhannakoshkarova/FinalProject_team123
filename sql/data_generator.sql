
CREATE TEMP TABLE gen_params AS
SELECT 300              AS n_premises,
       60                AS n_months,
       DATE '2022-01-01' AS start_month;

SELECT setseed(0.42);

TRUNCATE payment_allocation, payment_correction, payment, assessment,
         contribution_rule, premises_responsibility, payer, premises
RESTART IDENTITY CASCADE;

--contribution_rule
INSERT INTO contribution_rule (rule_code, purpose, fixed_amount, effective_from, effective_to) VALUES
('MAINT',   'Building maintenance',      500.00, DATE '2022-01-01', NULL),
('REPAIR',  'Repair works',              300.00, DATE '2022-01-01', NULL),
('ELEV',    'Elevator service',           90.00, DATE '2022-01-01', NULL),
('SECURITY','Building security',         120.00, DATE '2022-01-01', NULL),
('RESERVE', 'Reserve fund',              150.00, DATE '2022-01-01', NULL);

--Premises
INSERT INTO premises (apartment_number)
SELECT g::text
FROM gen_params, generate_series(1, n_premises) AS g;

--Payer
INSERT INTO payer (full_name, email)
SELECT
  (ARRAY['Olena','Ivan','Maria','Andrii','Sofia','Taras','Zhanna','Oleh'])[1 + (g % 8)]
  || ' ' ||
  (ARRAY['Kovalenko','Shevchenko','Lotman','Tkachenko','Melnyk','ExampleSurname','Kravchenko','Charnosh'])[1 + ((g / 8) % 8)],
  'payer' || g || '@example.com'
FROM gen_params, generate_series(1, n_premises * 3 / 2) AS g;


--premises_responsibility
INSERT INTO premises_responsibility (premises_id, payer_id, role, valid_from, valid_to)
SELECT g, g,
       CASE WHEN g % 10 = 0 THEN 'tenant' ELSE 'owner' END,
       DATE '2019-01-01', NULL
FROM gen_params, generate_series(1, n_premises) AS g;

INSERT INTO premises_responsibility (premises_id, payer_id, role, valid_from, valid_to)
SELECT g, n_premises + g / 2, 'owner', DATE '2015-01-01', DATE '2019-01-01'
FROM gen_params, generate_series(2, n_premises, 2) AS g;

-- assessment
INSERT INTO assessment (premises_id, rule_id, billing_month, assessed_amount)
SELECT p.premises_id, r.rule_id, m.month::date, r.fixed_amount
FROM premises p
CROSS JOIN contribution_rule r
CROSS JOIN gen_params gp
CROSS JOIN LATERAL generate_series(gp.start_month,
                                   gp.start_month + ((gp.n_months - 1) * INTERVAL '1 month'),
                                   INTERVAL '1 month') AS m(month)
WHERE m.month::date >= r.effective_from
  AND (r.effective_to IS NULL OR m.month::date < r.effective_to);


--payment  
--8%  of flat-months are never paid          
--10% of payments are partial (50% of total) 
--3%  have no known payer (name text only)
--channel mix: 60% bank, 25% terminal, 15% cash
INSERT INTO payment (premises_id, payer_id, payer_name_raw, payment_date, amount,
                     payment_channel, external_reference, recorded_by, recorded_at)
SELECT
  t.premises_id,
  CASE WHEN t.r_payer < 0.03 THEN NULL ELSE t.premises_id END,
  CASE WHEN t.r_payer < 0.03 THEN 'Unidentified transfer for flat ' || t.premises_id END,
  t.pay_date,
  CASE WHEN t.r_part < 0.10 THEN round(t.total * 0.5, 2) ELSE t.total END,
  t.channel,
  'REF-' || lpad(t.rn::text, 7, '0'),
  CASE t.channel WHEN 'cash_receipt' THEN 'cashier' ELSE 'system_import' END,
  t.pay_date + TIME '10:00'
FROM (
  SELECT s.*,
         s.billing_month + 1 + floor(s.r_day * 25)::int AS pay_date,
         CASE WHEN s.r_chan < 0.60 THEN 'bank_transfer'
              WHEN s.r_chan < 0.85 THEN 'terminal'
              ELSE 'cash_receipt' END AS channel,
         ROW_NUMBER() OVER (ORDER BY s.premises_id, s.billing_month) AS rn
  FROM (
    SELECT premises_id, billing_month, SUM(assessed_amount) AS total,
           random() AS r_skip, random() AS r_part, random() AS r_payer,
           random() AS r_chan, random() AS r_day
    FROM assessment
    GROUP BY premises_id, billing_month
  ) s
  WHERE s.r_skip >= 0.08
) t;

--payment_allocation
INSERT INTO payment_allocation (payment_id, assessment_id, allocated_amount,
                                status, allocated_by, allocated_at)
SELECT x.payment_id, x.assessment_id,
       LEAST(x.assessed_amount, x.amount - (x.cum - x.assessed_amount)),
       'active', 'system', x.payment_date + TIME '11:00'
FROM (
  SELECT p.payment_id, p.amount, p.payment_date,
         s.assessment_id, s.assessed_amount,
         SUM(s.assessed_amount) OVER (PARTITION BY p.payment_id
                                      ORDER BY s.assessment_id) AS cum
  FROM payment p
  JOIN assessment s
    ON s.premises_id = p.premises_id
   AND s.billing_month = date_trunc('month', p.payment_date)::date
) x
WHERE x.amount - (x.cum - x.assessed_amount) > 0;


--payment_correction(1.5% of payments)
INSERT INTO payment_correction (payment_id, correction_type, old_premises_id, new_premises_id,
                                reason, performed_by, performed_at)
SELECT p.payment_id,
       CASE WHEN p.payment_id % 132 = 0 THEN 'premises_reassignment' ELSE 'allocation_reversal' END,
       CASE WHEN p.payment_id % 132 = 0 THEN p.premises_id END,
       CASE WHEN p.payment_id % 132 = 0 THEN (p.premises_id % gp.n_premises) + 1 END,
       CASE WHEN p.payment_id % 132 = 0 THEN 'Payment was posted to the wrong flat'
            ELSE 'Allocation reversed after bank reconciliation' END,
       'accountant',
       p.payment_date + 5 + TIME '09:00'
FROM payment p, gen_params gp
WHERE p.payment_id % 66 = 0;

UPDATE payment_allocation a
SET status = 'reversed',
    reversed_by_correction_id = c.correction_id
FROM payment_correction c
WHERE c.payment_id = a.payment_id;

UPDATE payment p
SET premises_id = c.new_premises_id
FROM payment_correction c
WHERE c.payment_id = p.payment_id
  AND c.correction_type = 'premises_reassignment';


ANALYZE;
DROP TABLE gen_params;
