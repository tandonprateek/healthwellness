/**
 * AgentforceHistoryAction
 * Agentforce action: Get health history and AI precautions.
 * Called when the patient asks about their medical history or progress.
 */
public with sharing class AgentforceHistoryAction {

    public class HistoryInput {
        @InvocableVariable(required=true label='Patient Id')
        public Id patientId;
        @InvocableVariable(label='Max Records (default 10)')
        public Integer maxRecords;
    }

    public class HistoryOutput {
        @InvocableVariable(label='History JSON')
        public String historyJson;
        @InvocableVariable(label='Precautions JSON')
        public String precautionsJson;
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Message')
        public String message;
    }

    @InvocableMethod(
        label='Get Health History and Precautions'
        description='Returns the last 10 health events and AI-generated precautions for a patient. Use this to personalise advice based on recurring patterns.'
        category='Health Platform'
    )
    public static List<HistoryOutput> getHealthHistory(List<HistoryInput> inputs) {
        List<HistoryOutput> results = new List<HistoryOutput>();
        for (HistoryInput inp : inputs) {
            HistoryOutput out = new HistoryOutput();
            try {
                Integer lim = (inp.maxRecords != null && inp.maxRecords > 0)
                    ? inp.maxRecords : 10;
                List<Health_History__c> hist =
                    HealthHistoryService.getHistory(inp.patientId, lim);
                String precautions =
                    HealthHistoryService.getLatestPrecautions(inp.patientId);

                out.historyJson    = JSON.serialize(hist);
                out.precautionsJson = precautions != null ? precautions : '{}';
                out.success        = true;
                out.message        = hist.size() + ' history event(s) found';
            } catch (Exception e) {
                out.success     = false;
                out.historyJson = '{"error":"' + e.getMessage() + '"}';
                out.message     = e.getMessage();
            }
            results.add(out);
        }
        return results;
    }
}