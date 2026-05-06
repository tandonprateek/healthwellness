/**
 * AgentforceHealthActions
 * Apex invocable actions exposed to the Agentforce Health Wellness Coach Agent.
 *
 * RULE: Salesforce allows only ONE @InvocableMethod per class.
 * Each action is therefore its own class. This file contains the primary
 * action (Get Nutrition Plan). Additional actions are in separate files:
 *   - AgentforceSymptomAction.cls
 *   - AgentforceMedicineAction.cls
 *   - AgentforceHistoryAction.cls
 *   - AgentforceFitnessPlanAction.cls
 */
public with sharing class AgentforceHealthActions {

    // ── Input / Output DTOs ──────────────────────────────────────────────────

    public class NutritionInput {
        @InvocableVariable(required=true label='Patient Id')
        public Id patientId;
    }

    public class NutritionOutput {
        @InvocableVariable(label='Nutrition Plan JSON')
        public String nutritionPlanJson;
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Message')
        public String message;
    }

    // ── ACTION: Get Active Nutrition Plan ────────────────────────────────────

    @InvocableMethod(
        label='Get Active Nutrition Plan'
        description='Returns the active nutrition plan JSON for a patient. Use this when the patient asks about their diet, meals, or foods to eat/avoid.'
        category='Health Platform'
    )
    public static List<NutritionOutput> getNutritionPlan(List<NutritionInput> inputs) {
        List<NutritionOutput> results = new List<NutritionOutput>();
        for (NutritionInput inp : inputs) {
            NutritionOutput out = new NutritionOutput();
            try {
                List<Nutrition_Plan__c> plans = [
                    SELECT Plan_Name__c, Daily_Calories__c,
                           Protein_Target_g__c, Carb_Target_g__c, Fat_Target_g__c,
                           Foods_to_Avoid__c, Recommended_Foods__c,
                           Weekly_Meal_Plan__c, Precautions__c, AI_Rationale__c,
                           Status__c, Version__c
                    FROM Nutrition_Plan__c
                    WHERE Patient__c = :inp.patientId
                    AND   Status__c  = 'Active'
                    ORDER BY CreatedDate DESC LIMIT 1
                ];
                out.success          = true;
                out.nutritionPlanJson = plans.isEmpty()
                    ? '{"error":"No active nutrition plan found. Please upload a prescription first."}'
                    : JSON.serialize(plans[0]);
                out.message = plans.isEmpty() ? 'No plan found' : 'Plan retrieved';
            } catch (Exception e) {
                out.success          = false;
                out.nutritionPlanJson = '{"error":"' + e.getMessage() + '"}';
                out.message          = e.getMessage();
            }
            results.add(out);
        }
        return results;
    }
}