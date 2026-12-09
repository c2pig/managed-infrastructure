-- FinOps: daily cost by service and label, and cost per task. Needs the Cloud Billing export table, which exists only after a billing
-- admin enables Standard usage cost export into the billing_export dataset. Set BILLING_TABLE to
-- ${PROJECT_ID}.billing_export.gcp_billing_export_v1_<BILLING_ACCOUNT_ID with dashes as underscores>.
CREATE OR REPLACE VIEW `${PROJECT_ID}.telemetry.daily_cost` AS
SELECT
  DATE(usage_start_time) AS day,
  service.description AS service,
  project.id AS project_id,
  SUM(cost) + SUM(IFNULL((SELECT SUM(c.amount) FROM UNNEST(credits) c), 0)) AS net_cost,
  ANY_VALUE(currency) AS currency
FROM `${BILLING_TABLE}`
WHERE project.id = '${PROJECT_ID}'
GROUP BY day, service, project_id;

-- Cost per task: the day's net cost divided by the number of tasks (token exchanges by the agent) that day. A proxy until per-task
-- labels exist; at demo scale the day's cost is mostly fixed (KMS keys, Cloud Run idle), so read it as a trend, not an invoice line.
CREATE OR REPLACE VIEW `${PROJECT_ID}.telemetry.cost_per_task` AS
WITH tasks AS (
  SELECT DATE(timestamp) AS day, COUNT(DISTINCT task_id) AS tasks
  FROM `${PROJECT_ID}.telemetry.afi_events`
  WHERE type = 'token.exchanged' AND task_id IS NOT NULL
  GROUP BY day
), cost AS (
  SELECT day, SUM(net_cost) AS net_cost FROM `${PROJECT_ID}.telemetry.daily_cost` GROUP BY day
)
SELECT cost.day, cost.net_cost, IFNULL(tasks.tasks, 0) AS tasks, SAFE_DIVIDE(cost.net_cost, tasks.tasks) AS cost_per_task
FROM cost LEFT JOIN tasks USING (day);
