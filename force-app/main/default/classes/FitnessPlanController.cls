/**
 * FitnessPlanController
 * Apex controller for the fitnessPlanViewer LWC.
 */
public with sharing class FitnessPlanController {

    @AuraEnabled(cacheable=true)
    public static Fitness_Plan__c getActivePlan(Id patientId) {
        List<Fitness_Plan__c> plans = [
            SELECT Id, Plan_Name__c, Status__c, Generated_Date__c, Version__c,
                   Intensity_Level__c, Weekly_Sessions__c, Session_Duration_min__c,
                   Medical_Clearance_Required__c, Exercises_to_Avoid__c,
                   Weekly_Schedule__c, Heart_Rate_Zones__c, Rehab_Notes__c,
                   AI_Rationale__c
            FROM Fitness_Plan__c
            WHERE Patient__c = :patientId AND Status__c = 'Active'
            ORDER BY Generated_Date__c DESC
            LIMIT 1
        ];
        return plans.isEmpty() ? null : plans[0];
    }

    @AuraEnabled
    public static void regeneratePlan(Id patientId) {
        List<Prescription__c> rxList = [
            SELECT Id FROM Prescription__c
            WHERE Patient__c = :patientId AND Parse_Status__c = 'Parsed'
            ORDER BY Upload_Date__c DESC LIMIT 1
        ];
        if (rxList.isEmpty()) {
            throw new AuraHandledException('No parsed prescription found.');
        }
        System.enqueueJob(new HealthPlanOrchestrator(
            patientId, rxList[0].Id, 'FITNESS'));
    }
}