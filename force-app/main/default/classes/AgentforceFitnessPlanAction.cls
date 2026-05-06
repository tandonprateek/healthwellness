/**
 * AgentforceFitnessPlanAction
 * Agentforce action: Get active fitness plan for a patient.
 * Called when the patient asks about workouts, exercises, or physical activity.
 */
public with sharing class AgentforceFitnessPlanAction {

    public class FitnessInput {
        @InvocableVariable(required=true label='Patient Id')
        public Id patientId;
    }

    public class FitnessOutput {
        @InvocableVariable(label='Fitness Plan JSON')
        public String fitnessPlanJson;
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Message')
        public String message;
    }

    @InvocableMethod(
        label='Get Active Fitness Plan'
        description='Returns the active fitness plan JSON for a patient including weekly schedule, exercises to avoid, heart rate zones, and rehab notes.'
        category='Health Platform'
    )
    public static List<FitnessOutput> getFitnessPlan(List<FitnessInput> inputs) {
        List<FitnessOutput> results = new List<FitnessOutput>();
        for (FitnessInput inp : inputs) {
            FitnessOutput out = new FitnessOutput();
            try {
                List<Fitness_Plan__c> plans = [
                    SELECT Plan_Name__c, Intensity_Level__c, Weekly_Sessions__c,
                           Session_Duration_min__c, Medical_Clearance_Required__c,
                           Exercises_to_Avoid__c, Weekly_Schedule__c,
                           Heart_Rate_Zones__c, Rehab_Notes__c, AI_Rationale__c,
                           Status__c
                    FROM Fitness_Plan__c
                    WHERE Patient__c = :inp.patientId
                    AND   Status__c  = 'Active'
                    ORDER BY CreatedDate DESC LIMIT 1
                ];
                out.success        = true;
                out.fitnessPlanJson = plans.isEmpty()
                    ? '{"error":"No active fitness plan found."}'
                    : JSON.serialize(plans[0]);
                out.message = plans.isEmpty() ? 'No plan found' : 'Plan retrieved';
            } catch (Exception e) {
                out.success        = false;
                out.fitnessPlanJson = '{"error":"' + e.getMessage() + '"}';
                out.message        = e.getMessage();
            }
            results.add(out);
        }
        return results;
    }
}