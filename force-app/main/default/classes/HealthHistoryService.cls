/**
 * HealthHistoryService
 * Central service for writing to Health_History__c (immutable audit log).
 *
 * FIX: Only ONE @InvocableMethod is allowed per class.
 * "Generate Patient Precautions" is now in HealthPrecautionAction.cls
 * This class retains logEventInvocable as its sole @InvocableMethod.
 */
public with sharing class HealthHistoryService {

    public static final String EVT_CONDITION_DIAGNOSED   = 'Condition Diagnosed';
    public static final String EVT_CONDITION_REACTIVATED = 'Condition Reactivated';
    public static final String EVT_PRESCRIPTION_UPLOADED = 'Prescription Uploaded';
    public static final String EVT_PLAN_GENERATED        = 'Plan Generated';
    public static final String EVT_SYMPTOM_CHECK         = 'Symptom Check';
    public static final String EVT_PLAN_ARCHIVED         = 'Plan Archived';
    public static final String EVT_PRECAUTION_UPDATED    = 'Precaution Updated';
    public static final String EVT_ERROR                 = 'Error';

    // ── Apex-callable log methods ────────────────────────────────────────────

    public static void logEvent(Id patientId, String eventType, String description) {
        logEvent(patientId, eventType, description, null);
    }

    public static void logEvent(Id patientId, String eventType,
                                String description, String aiPrecautions) {
        if (patientId == null || String.isBlank(eventType)) return;
        insert new Health_History__c(
            Patient__c           = patientId,
            Event_Type__c        = eventType,
            Event_Description__c = description != null ? description.left(32768) : null,
            Event_Date__c        = DateTime.now(),
            AI_Precautions__c    = aiPrecautions != null ? aiPrecautions.left(32768) : null
        );
    }

    public static void logPlanGeneration(Id patientId, Id prescriptionId) {
        List<Prescription__c> rx = [SELECT Prescribing_Doctor__c
            FROM Prescription__c WHERE Id = :prescriptionId LIMIT 1];
        String doc = (!rx.isEmpty() && rx[0].Prescribing_Doctor__c != null)
            ? ' by ' + rx[0].Prescribing_Doctor__c : '';
        logEvent(patientId, EVT_PLAN_GENERATED,
            'Nutrition and Fitness plans generated from prescription' + doc);
    }

    public static void logPrescriptionUpload(Id patientId, Id prescriptionId) {
        List<Prescription__c> rx = [SELECT File_Name__c, Prescribing_Doctor__c
            FROM Prescription__c WHERE Id = :prescriptionId LIMIT 1];
        if (rx.isEmpty()) return;
        logEvent(patientId, EVT_PRESCRIPTION_UPLOADED,
            'Prescription uploaded: ' + rx[0].File_Name__c
            + (rx[0].Prescribing_Doctor__c != null
                ? ' — by ' + rx[0].Prescribing_Doctor__c : ''));
    }

    public static void logError(Id patientId, String context, String msg) {
        if (patientId == null) return;
        logEvent(patientId, EVT_ERROR, '[' + context + '] ' + msg);
    }

    // ── SINGLE @InvocableMethod ──────────────────────────────────────────────

    @InvocableMethod(
        label='Log Health History Event'
        description='Writes an immutable event to Health_History__c. Use in Flows to audit any health event.'
        category='Health Platform'
    )
    public static void logEventInvocable(List<HistoryEventInput> inputs) {
        List<Health_History__c> records = new List<Health_History__c>();
        for (HistoryEventInput inp : inputs) {
            if (inp.patientId == null || String.isBlank(inp.eventType)) continue;
            records.add(new Health_History__c(
                Patient__c           = inp.patientId,
                Event_Type__c        = inp.eventType,
                Event_Description__c = inp.description != null
                    ? inp.description.left(32768) : null,
                Event_Date__c        = DateTime.now(),
                AI_Precautions__c    = inp.aiPrecautions != null
                    ? inp.aiPrecautions.left(32768) : null
            ));
        }
        if (!records.isEmpty()) insert records;
    }

    // ── Query helpers ────────────────────────────────────────────────────────

    public static List<Health_History__c> getHistory(Id patientId, Integer pageSize) {
        Integer lim = (pageSize != null && pageSize > 0) ? pageSize : 10;
        return [
            SELECT Id, Event_Type__c, Event_Description__c,
                   Event_Date__c, AI_Precautions__c
            FROM Health_History__c
            WHERE Patient__c = :patientId
            ORDER BY Event_Date__c DESC LIMIT :lim
        ];
    }

    public static String getLatestPrecautions(Id patientId) {
        List<Health_History__c> recs = [
            SELECT AI_Precautions__c FROM Health_History__c
            WHERE Patient__c = :patientId
            AND Event_Type__c = :EVT_PRECAUTION_UPDATED
            //AND AI_Precautions__c != null
            ORDER BY Event_Date__c DESC LIMIT 1
        ];
        return recs.isEmpty() ? null : recs[0].AI_Precautions__c;
    }

    // ── DTO ──────────────────────────────────────────────────────────────────

    public class HistoryEventInput {
        @InvocableVariable(required=true  label='Patient Id')        public Id     patientId;
        @InvocableVariable(required=true  label='Event Type')        public String eventType;
        @InvocableVariable(required=true  label='Event Description') public String description;
        @InvocableVariable(label='AI Precautions')                   public String aiPrecautions;
    }
}