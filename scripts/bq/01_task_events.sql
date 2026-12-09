-- Decision events from the Workbench 5 engine, flattened. Source: log sink afi-decision-events-to-bq (Cloud Run stdout, afi.event/v1).
-- Run with: bq query --use_legacy_sql=false --project_id=PROJECT < 01_task_events.sql   (replace PROJECT or use ${PROJECT_ID} via envsubst)
CREATE OR REPLACE VIEW `${PROJECT_ID}.telemetry.afi_events` AS
SELECT
  timestamp,
  jsonPayload.afi_event.event_id AS event_id,
  jsonPayload.afi_event.trace_id AS trace_id,
  jsonPayload.afi_event.task_id AS task_id,
  jsonPayload.afi_event.session_id AS session_id,
  jsonPayload.afi_event.type AS type,
  jsonPayload.afi_event.system AS system,
  jsonPayload.afi_event.action AS action,
  jsonPayload.afi_event.decision AS decision,
  jsonPayload.afi_event.reason_code AS reason_code,
  jsonPayload.afi_event.severity AS severity,
  jsonPayload.afi_event.actor.user AS actor_pseudo_id,
  jsonPayload.afi_event.ledger.written AS ledger_written,
  jsonPayload.afi_event.ledger.seq AS ledger_seq
FROM `${PROJECT_ID}.telemetry.run_googleapis_com_stdout`
WHERE jsonPayload.afi_event.schema = 'afi.event/v1';
