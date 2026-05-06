/**
 * NutritionPlanController
 * Apex controller for the nutritionPlanViewer LWC.
 */
public with sharing class NutritionPlanController {

    @AuraEnabled(cacheable=true)
    public static Nutrition_Plan__c getActivePlan(Id patientId) {
        List<Nutrition_Plan__c> plans = [
            SELECT Id, Plan_Name__c, Status__c, Generated_Date__c, Version__c,
                   Daily_Calories__c, Protein_Target_g__c, Carb_Target_g__c,
                   Fat_Target_g__c, Foods_to_Avoid__c, Recommended_Foods__c,
                   Weekly_Meal_Plan__c, Precautions__c, AI_Rationale__c,
                   Source_Prescription__c
            FROM Nutrition_Plan__c
            WHERE Patient__c = :patientId AND Status__c = 'Active'
            ORDER BY Generated_Date__c DESC
            LIMIT 1
        ];
        return plans.isEmpty() ? null : plans[0];
    }

    @AuraEnabled
    public static void regeneratePlan(Id patientId) {
        // Get the latest prescription for this patient
        List<Prescription__c> rxList = [
            SELECT Id FROM Prescription__c
            WHERE Patient__c = :patientId AND Parse_Status__c = 'Parsed'
            ORDER BY Upload_Date__c DESC LIMIT 1
        ];
        if (rxList.isEmpty()) {
            throw new AuraHandledException(
                'No parsed prescription found. Please upload a prescription first.');
        }
        // Re-enqueue orchestration (NUTRITION step only)
        System.enqueueJob(new HealthPlanOrchestrator(
            patientId, rxList[0].Id, 'NUTRITION'));
    }
}