/**
 * AgentforceSymptomAction
 * Agentforce action: Create a Symptom_Check__c record and trigger AI analysis.
 * Called by the Agent when the patient reports symptoms in the chat.
 */
public with sharing class AgentforceSymptomAction {

    public class SymptomInput {
        @InvocableVariable(required=true  label='Patient Id')
        public Id patientId;
        @InvocableVariable(required=true  label='Reported Symptoms')
        public String symptoms;
        @InvocableVariable(label='Symptom Duration')
        public String duration;
    }

    public class SymptomOutput {
        @InvocableVariable(label='Symptom Check Id')
        public String symptomCheckId;
        @InvocableVariable(label='AI Assessment JSON')
        public String assessmentJson;
        @InvocableVariable(label='Severity Level')
        public String severityLevel;
        @InvocableVariable(label='Recommended Action')
        public String recommendedAction;
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Message')
        public String message;
    }

    @InvocableMethod(
        label='Create Symptom Check'
        description='Records patient symptoms, runs AI triage, and returns severity assessment. Call this whenever a patient describes any health symptom or complaint.'
        category='Health Platform'
    )
    public static List<SymptomOutput> createSymptomCheck(List<SymptomInput> inputs) {
        List<SymptomOutput> results = new List<SymptomOutput>();
        for (SymptomInput inp : inputs) {
            SymptomOutput out = new SymptomOutput();
            try {
                // 1. Insert preliminary record
                Symptom_Check__c sc = new Symptom_Check__c(
                    Patient__c           = inp.patientId,
                    Reported_Symptoms__c = inp.symptoms,
                    Symptom_Duration__c  = inp.duration,
                    Check_Date__c        = DateTime.now(),
                    Severity_Level__c    = 'Moderate'
                );
                insert sc;

                // 2. Get active medications for context
                List<Medicine__c> meds = [
                    SELECT Medicine_Name__c, Side_Effects__c, Dosage__c
                    FROM Medicine__c
                    WHERE Prescription__r.Patient__c = :inp.patientId
                    AND   Is_Active__c = true
                ];

                // 3. Call Einstein for analysis
                String aiResponse = EinsteinPromptService.callPromptTemplatePublic(
                    'Analyze_Symptoms',
                    new Map<String, String>{
                        'symptoms'    => inp.symptoms,
                        'duration'    => inp.duration != null ? inp.duration : 'Not specified',
                        'medications' => JSON.serialize(meds)
                    }
                );

                // 4. Parse and update record
                String severity = 'Moderate';
                String action   = 'See Doctor';
                String cleanResponse = aiResponse;

                try {
                    String clean = aiResponse.trim()
                        .removeStart('```json').removeStart('```')
                        .removeEnd('```').trim();
                    Map<String,Object> parsed =
                        (Map<String,Object>) JSON.deserializeUntyped(clean);
                    severity = parsed.get('severityLevel') != null
                        ? String.valueOf(parsed.get('severityLevel')) : 'Moderate';
                    action   = parsed.get('recommendedAction') != null
                        ? String.valueOf(parsed.get('recommendedAction')) : 'See Doctor';
                    cleanResponse = clean;
                } catch (Exception je) { /* use defaults */ }

                update new Symptom_Check__c(
                    Id                    = sc.Id,
                    AI_Assessment__c      = cleanResponse.left(32768),
                    Severity_Level__c     = severity,
                    Recommended_Action__c = action,
                    Doctor_Notified__c    = (severity == 'Emergency' || severity == 'Severe')
                );

                // 5. Log to health history
                HealthHistoryService.logEvent(
                    inp.patientId,
                    HealthHistoryService.EVT_SYMPTOM_CHECK,
                    'Symptom check via AI Agent — Severity: ' + severity
                );

                out.symptomCheckId  = sc.Id;
                out.assessmentJson  = cleanResponse;
                out.severityLevel   = severity;
                out.recommendedAction = action;
                out.success         = true;
                out.message         = 'Symptom check completed';

            } catch (Exception e) {
                out.success = false;
                out.message = e.getMessage();
                out.assessmentJson = '{"error":"' + e.getMessage() + '"}';
            }
            results.add(out);
        }
        return results;
    }
}