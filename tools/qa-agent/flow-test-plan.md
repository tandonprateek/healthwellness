# Flow Test Plan

Generated flow list and suggested tests

## Daily Precaution Scheduler
- File: Daily_Precaution_Scheduler.flow-meta.xml
- Trigger: Scheduled
- Suggested tests:
  - Validate flow runs on expected trigger
  - For Scheduled flows: ensure the schedule exists and performs expected queries
  - For each action call (Apex): add assertions that Apex action enqueued or updated records

## GeneratePlans
- File: Health_Plan_Generator.flow-meta.xml
- Trigger: RecordAfterSave
- Suggested tests:
  - Validate flow runs on expected trigger
  - For Scheduled flows: ensure the schedule exists and performs expected queries
  - For each action call (Apex): add assertions that Apex action enqueued or updated records

## CallPrescriptionParser
- File: Prescription_Parse_Trigger.flow-meta.xml
- Trigger: RecordAfterSave
- Suggested tests:
  - Validate flow runs on expected trigger
  - For Scheduled flows: ensure the schedule exists and performs expected queries
  - For each action call (Apex): add assertions that Apex action enqueued or updated records
