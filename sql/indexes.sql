CREATE INDEX idx_assessment_billing_month ON assessment (billing_month);
CREATE INDEX idx_alloc_assessment_active ON payment_allocation (assessment_id) WHERE status = 'active';
ANALYZE assessment;
ANALYZE payment_allocation;