-- Executive one pager: a few numbers with trend, per day. Source views: afi_events, cost_per_task.
CREATE OR REPLACE VIEW `${PROJECT_ID}.telemetry.exec_kpis` AS
SELECT
  DATE(timestamp) AS day,
  COUNT(DISTINCT IF(type = 'token.exchanged', task_id, NULL)) AS tasks,
  COUNTIF(type = 'approval.granted') AS human_approvals,
  COUNTIF(decision = 'deny' AND reason_code IN ('SCOPE_ESCALATION','SOD_VIOLATION','APPROVAL_CONSUMED','APPROVAL_ARGS_MISMATCH','SUMMARY_ARGS_MISMATCH','AUDIENCE_MISMATCH','CHAIN_REVOKED')) AS risky_actions_prevented,
  COUNTIF(severity = 'critical') AS critical_events,
  COUNTIF(reason_code IN ('LEDGER_TAMPER_DETECTED','EVIDENCE_GAP','LEDGER_APPEND_FAILED','EVIDENCE_STORE_FAILED')) AS control_exceptions
FROM `${PROJECT_ID}.telemetry.afi_events`
GROUP BY day;
