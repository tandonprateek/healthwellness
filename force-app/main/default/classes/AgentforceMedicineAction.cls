/**
 * AgentforceMedicineAction
 * Agentforce action: Get medication restrictions for a patient.
 * Called when the patient asks about their medications, what to avoid, or side effects.
 */
public with sharing class AgentforceMedicineAction {

    public class MedicineInput {
        @InvocableVariable(required=true label='Patient Id')
        public Id patientId;
    }

    public class MedicineOutput {
        @InvocableVariable(label='Medications JSON')
        public String medicationsJson;
        @InvocableVariable(label='Active Medicine Count')
        public Integer activeMedicineCount;
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Message')
        public String message;
    }

    @InvocableMethod(
        label='Get Medication Restrictions'
        description='Returns all active medications with food restrictions, exercise restrictions, drug interactions, and side effects. Use this before giving any nutrition or fitness advice.'
        category='Health Platform'
    )
    public static List<MedicineOutput> getMedicineRestrictions(List<MedicineInput> inputs) {
        List<MedicineOutput> results = new List<MedicineOutput>();
        for (MedicineInput inp : inputs) {
            MedicineOutput out = new MedicineOutput();
            try {
                List<Medicine__c> meds = [
                    SELECT Medicine_Name__c, Generic_Name__c, Dosage__c, Frequency__c,
                           Food_Restrictions__c, Exercise_Restrictions__c,
                           Drug_Interactions__c, Side_Effects__c,
                           AI_Nutrition_Impact__c, Is_Active__c
                    FROM Medicine__c
                    WHERE Prescription__r.Patient__c = :inp.patientId
                    AND   Is_Active__c = true
                    ORDER BY Medicine_Name__c ASC
                ];
                out.medicationsJson     = JSON.serialize(meds);
                out.activeMedicineCount = meds.size();
                out.success             = true;
                out.message             = meds.size() + ' active medication(s) found';
            } catch (Exception e) {
                out.success         = false;
                out.medicationsJson = '{"error":"' + e.getMessage() + '"}';
                out.message         = e.getMessage();
            }
            results.add(out);
        }
        return results;
    }
}