DROP TABLE IF EXISTS payment_allocation;
DROP TABLE IF EXISTS payment_correction;
DROP TABLE IF EXISTS payment;
DROP TABLE IF EXISTS assessment;
DROP TABLE IF EXISTS contribution_rule;
DROP TABLE IF EXISTS premises_responsibility;
DROP TABLE IF EXISTS payer;
DROP TABLE IF EXISTS premises;

CREATE TABLE premises (
    premises_id SERIAL PRIMARY KEY,
    apartment_number TEXT NOT NULL UNIQUE CHECK (apartment_number <> '')
);

CREATE TABLE payer (
    payer_id SERIAL PRIMARY KEY,
    full_name TEXT NOT NULL CHECK (full_name <> ''),
    email TEXT NOT NULL UNIQUE CHECK (email <> '')
);

CREATE TABLE premises_responsibility (
    responsibility_id SERIAL PRIMARY KEY,
    premises_id INT NOT NULL REFERENCES premises(premises_id),
    payer_id INT NOT NULL REFERENCES payer(payer_id),
    role TEXT NOT NULL CHECK (role IN ('owner', 'tenant', 'representative')),
    valid_from DATE NOT NULL,
    valid_to DATE,
    UNIQUE (premises_id, payer_id, valid_from),
    CHECK (valid_to IS NULL OR valid_to > valid_from)
);

CREATE UNIQUE INDEX uq_current_responsibility
ON premises_responsibility (premises_id)
WHERE valid_to IS NULL;

CREATE TABLE contribution_rule (
    rule_id SERIAL PRIMARY KEY,
    rule_code TEXT NOT NULL CHECK (rule_code <> ''),
    purpose TEXT NOT NULL CHECK (purpose <> ''),
    fixed_amount NUMERIC(12, 2) NOT NULL CHECK (fixed_amount > 0),
    effective_from DATE NOT NULL,
    effective_to DATE,
    UNIQUE (rule_code, effective_from),
    CHECK (effective_to IS NULL OR effective_to > effective_from)
);

CREATE TABLE assessment (
    assessment_id SERIAL PRIMARY KEY,
    premises_id INT NOT NULL REFERENCES premises(premises_id),
    rule_id INT NOT NULL REFERENCES contribution_rule(rule_id),
    billing_month DATE NOT NULL,
    assessed_amount NUMERIC(12, 2) NOT NULL CHECK (assessed_amount > 0),
    UNIQUE (premises_id, billing_month, rule_id)
);

CREATE TABLE payment (
    payment_id SERIAL PRIMARY KEY,
    premises_id INT NOT NULL REFERENCES premises(premises_id),
    payer_id INT REFERENCES payer(payer_id),
    payer_name_raw TEXT CHECK (payer_name_raw <> ''),
    payment_date DATE NOT NULL,
    amount NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    payment_channel TEXT NOT NULL CHECK (payment_channel IN ('bank_transfer', 'cash_receipt', 'terminal')),
    external_reference TEXT NOT NULL CHECK (external_reference <> ''),
    recorded_by TEXT NOT NULL CHECK (recorded_by <> ''),
    recorded_at TIMESTAMP NOT NULL DEFAULT NOW(),
    UNIQUE (payment_channel, external_reference),
    CHECK (payer_id IS NOT NULL OR payer_name_raw IS NOT NULL)
);

CREATE TABLE payment_correction (
    correction_id SERIAL PRIMARY KEY,
    payment_id INT NOT NULL REFERENCES payment(payment_id),
    correction_type TEXT NOT NULL CHECK (correction_type IN ('premises_reassignment', 'allocation_reversal')),
    old_premises_id INT REFERENCES premises(premises_id),
    new_premises_id INT REFERENCES premises(premises_id),
    reason TEXT NOT NULL CHECK (reason <> ''),
    performed_by TEXT NOT NULL CHECK (performed_by <> ''),
    performed_at TIMESTAMP NOT NULL DEFAULT NOW(),
    CHECK (
        (correction_type = 'premises_reassignment'
         AND old_premises_id IS NOT NULL
         AND new_premises_id IS NOT NULL
         AND old_premises_id <> new_premises_id)
        OR
        (correction_type = 'allocation_reversal'
         AND old_premises_id IS NULL
         AND new_premises_id IS NULL)
    )
);

CREATE TABLE payment_allocation (
    allocation_id SERIAL PRIMARY KEY,
    payment_id INT NOT NULL REFERENCES payment(payment_id),
    assessment_id INT NOT NULL REFERENCES assessment(assessment_id),
    allocated_amount NUMERIC(12, 2) NOT NULL CHECK (allocated_amount > 0),
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'reversed')),
    allocated_by TEXT NOT NULL CHECK (allocated_by <> ''),
    allocated_at TIMESTAMP NOT NULL DEFAULT NOW(),
    reversed_by_correction_id INT REFERENCES payment_correction(correction_id),
    CHECK (
        (status = 'active' AND reversed_by_correction_id IS NULL)
        OR
        (status = 'reversed' AND reversed_by_correction_id IS NOT NULL)
    )
);

CREATE UNIQUE INDEX uq_active_allocation
ON payment_allocation (payment_id, assessment_id)
WHERE status = 'active';