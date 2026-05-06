/**
 * PatientDashboardController
 * Apex controller for the healthDashboard LWC top bar summary.
 * Returns a lightweight summary object to avoid multiple wire calls.
 */
public with sharing class PatientDashboardController {

    public class PatientSummary {
        @AuraEnabled public Integer           activeConditions;
        @AuraEnabled public Integer           activeMedications;
        @AuraEnabled public Prescription__c   latestPrescription;
        @AuraEnabled public Boolean           hasActivePlan;
    }

    @AuraEnabled(cacheable=true)
    public static PatientSummary getPatientSummary(Id patientId) {
        PatientSummary s = new PatientSummary();

        s.activeConditions = [
            SELECT COUNT() FROM Health_Condition__c
            WHERE Patient__c = :patientId AND Status__c = 'Active'
        ];

        s.activeMedications = [
            SELECT COUNT() FROM Medicine__c
            WHERE Prescription__r.Patient__c = :patientId AND Is_Active__c = true
        ];

        List<Prescription__c> rxList = [
            SELECT Id, File_Name__c, Upload_Date__c, Prescribing_Doctor__c, Parse_Status__c
            FROM Prescription__c
            WHERE Patient__c = :patientId
            ORDER BY Upload_Date__c DESC LIMIT 1
        ];
        s.latestPrescription = rxList.isEmpty() ? null : rxList[0];

        s.hasActivePlan = ![
            SELECT Id FROM Nutrition_Plan__c
            WHERE Patient__c = :patientId AND Status__c = 'Active' LIMIT 1
        ].isEmpty();

        return s;
    }
}