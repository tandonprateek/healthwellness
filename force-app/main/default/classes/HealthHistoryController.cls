/**
 * HealthHistoryController
 * Apex controller for the healthHistoryTimeline LWC.
 */
public with sharing class HealthHistoryController {

    @AuraEnabled(cacheable=true)
    public static List<Health_History__c> getHistory(Id patientId, Integer pageSize) {
        return HealthHistoryService.getHistory(patientId, pageSize);
    }

    @AuraEnabled(cacheable=true)
    public static String getPrecautions(Id patientId) {
        return HealthHistoryService.getLatestPrecautions(patientId);
    }
}