/**
 * HealthPrecautionAction
 * Single @InvocableMethod class: Generate AI precautions for a patient.
 * Called by the Daily_Precaution_Scheduler Flow (Scheduled, runs daily at 6 AM).
 *
 * Extracted from HealthHistoryService to comply with the one-InvocableMethod-per-class rule.
 */
public with sharing class HealthPrecautionAction {

    public class PrecautionInput {
        @InvocableVariable(required=true label='Patient Id')
        public Id patientId;
    }

    @InvocableMethod(
        label='Generate Patient Precautions'
        description='Runs AI precaution analysis based on health history and active conditions. Enqueues a Queueable job — does not block the Flow transaction.'
        category='Health Platform'
    )
    public static void generatePrecautions(List<PrecautionInput> inputs) {
        for (PrecautionInput inp : inputs) {
            if (inp.patientId != null) {
                System.enqueueJob(new PrecautionJob(inp.patientId));
            }
        }
    }

    public static void generatePrecautions(List<Id> inputs) {
        for (Id inp : inputs) {
            if (inp != null) {
                System.enqueueJob(new PrecautionJob(inp));
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────

    private class PrecautionJob implements Queueable, Database.AllowsCallouts {

        private Id patientId;
        public PrecautionJob(Id patientId) { this.patientId = patientId; }

        public void execute(QueueableContext ctx) {
            try {
                List<Health_History__c> history = [
                    SELECT Event_Type__c, Event_Description__c, Event_Date__c
                    FROM Health_History__c
                    WHERE Patient__c = :patientId
                    ORDER BY Event_Date__c DESC LIMIT 20
                ];
                List<Health_Condition__c> conditions = [
                    SELECT Condition_Name__c, Severity__c, Is_Chronic__c
                    FROM Health_Condition__c
                    WHERE Patient__c = :patientId AND Status__c = 'Active'
                ];

                String precautionsJson = EinsteinPromptService.callPromptTemplatePublicAI(
                    'Generate_Precautions_From_History',
                    new Map<String, String>{
                        'healthHistory'     => JSON.serialize(history),
                        'currentConditions' => JSON.serialize(conditions)
                    }
                );

                // Write to history log
                insert new Health_History__c(
                    Patient__c           = patientId,
                    Event_Type__c        = HealthHistoryService.EVT_PRECAUTION_UPDATED,
                    Event_Description__c = 'Daily AI precaution analysis completed',
                    Event_Date__c        = DateTime.now(),
                    AI_Precautions__c    = precautionsJson != null
                        ? precautionsJson.left(32768) : null
                );

                // Push precaution text to active plans
                pushToActivePlans(patientId, precautionsJson);

            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR,
                    'HealthPrecautionAction.PrecautionJob [' + patientId + ']: '
                    + e.getMessage());
            }
        }

        private void pushToActivePlans(Id patientId, String precautionsJson) {
            if (String.isBlank(precautionsJson)) return;
            String plainText = extractPlainText(precautionsJson);

            List<Nutrition_Plan__c> nPlans = [
                SELECT Id FROM Nutrition_Plan__c
                WHERE Patient__c = :patientId AND Status__c = 'Active'
                ORDER BY CreatedDate DESC LIMIT 1
            ];
            if (!nPlans.isEmpty()) {
                update new Nutrition_Plan__c(
                    Id = nPlans[0].Id, Precautions__c = plainText);
            }
        }

        private String extractPlainText(String jsonStr) {
            try {
                Map<String,Object> parsed =
                    (Map<String,Object>) JSON.deserializeUntyped(jsonStr);
                List<Object> crits = (List<Object>) parsed.get('criticalPrecautions');
                List<String> lines = new List<String>();
                if (crits != null) {
                    for (Object c : crits) {
                        Map<String,Object> cm = (Map<String,Object>) c;
                        lines.add('• [' + cm.get('category') + '] ' + cm.get('precaution'));
                    }
                }
                return String.join(lines, '\n').left(32768);
            } catch (Exception e) {
                return jsonStr.left(32768);
            }
        }
    }
}