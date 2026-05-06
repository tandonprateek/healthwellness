/**
 * CommunityPatientContext
 * Resolves the Patient_Profile__c Id for the currently logged-in
 * community user. Called by all community LWC components on page load.
 *
 * Matching logic:
 *   1. OwnerId match (primary — patient owns their own profile)
 *   2. Email match via Contact (fallback)
 */
public with sharing class CommunityPatientContext {

    public class PatientContext {
        @AuraEnabled public Id     patientId;
        @AuraEnabled public String firstName;
        @AuraEnabled public String lastName;
        @AuraEnabled public Boolean hasProfile;
        @AuraEnabled public Boolean hasActivePlan;
    }

    @AuraEnabled(cacheable=true)
    public static PatientContext getCurrentContext() {
        PatientContext ctx = new PatientContext();

        // 1. Try to find by OwnerId (fastest — patient owns their record)
        List<Patient_Profile__c> byOwner = [
            SELECT Id, First_Name__c, Last_Name__c
            FROM Patient_Profile__c
            WHERE OwnerId   = :UserInfo.getUserId()
            AND   Status__c = 'Active'
            LIMIT 1
        ];

        if (!byOwner.isEmpty()) {
            ctx.patientId  = byOwner[0].Id;
            ctx.firstName  = byOwner[0].First_Name__c;
            ctx.lastName   = byOwner[0].Last_Name__c;
            ctx.hasProfile = true;
        } else {
            // 2. Fallback: match via Contact email
            String currentEmail = UserInfo.getUserEmail();
            List<Patient_Profile__c> byEmail = [
                SELECT Id, First_Name__c, Last_Name__c
                FROM Patient_Profile__c
                WHERE Patient_Email__c = :currentEmail
                AND   Status__c        = 'Active'
                LIMIT 1
            ];
            if (!byEmail.isEmpty()) {
                ctx.patientId  = byEmail[0].Id;
                ctx.firstName  = byEmail[0].First_Name__c;
                ctx.lastName   = byEmail[0].Last_Name__c;
                ctx.hasProfile = true;
            } else {
                ctx.hasProfile = false;
            }
        }

        // Check if they have an active plan
        if (ctx.patientId != null) {
            ctx.hasActivePlan = ![
                SELECT Id FROM Nutrition_Plan__c
                WHERE Patient__c = :ctx.patientId
                AND   Status__c  = 'Active'
                LIMIT 1
            ].isEmpty();
        }

        return ctx;
    }

    @AuraEnabled(cacheable=true)
    public static Id getCurrentPatientId() {
        PatientContext ctx = getCurrentContext();
        return ctx.hasProfile ? ctx.patientId : null;
    }
}