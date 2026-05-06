/**
 * PatientDataBuilder
 * Assembles comprehensive patient context string for AI prompts.
 * Includes history, current medications, conditions, and BMI.
 */
public with sharing class PatientDataBuilder {

    public static Patient_Profile__c getFullProfile(Id patientId) {
        return [
            SELECT Id, First_Name__c, Date_of_Birth__c, Gender__c,
                   Height_cm__c, Weight_kg__c, BMI__c, Blood_Type__c,
                   Allergies__c, Dietary_Preferences__c, Activity_Level__c,
                   Fitness_Goal__c
            FROM Patient_Profile__c WHERE Id = :patientId LIMIT 1
        ];
    }

    public static String buildAIContext(
            Patient_Profile__c patient, Id prescriptionId) {

        // Active medications
        List<Medicine__c> meds = [
            SELECT Medicine_Name__c, Dosage__c, Frequency__c,
                   Food_Restrictions__c, Exercise_Restrictions__c,
                   Side_Effects__c, Drug_Interactions__c
            FROM Medicine__c
            WHERE Prescription__r.Patient__c = :patient.Id
            AND Is_Active__c = true
            ORDER BY CreatedDate DESC
        ];

        // Active health conditions
        List<Health_Condition__c> conditions = [
            SELECT Condition_Name__c, Severity__c,
                   Is_Chronic__c, Onset_Date__c
            FROM Health_Condition__c
            WHERE Patient__c = :patient.Id
            AND Status__c = 'Active'
        ];

        // Last 5 health history entries (precautions)
        List<Health_History__c> history = [
            SELECT Event_Type__c, Event_Description__c, Event_Date__c,
                   AI_Precautions__c
            FROM Health_History__c
            WHERE Patient__c = :patient.Id
            ORDER BY Event_Date__c DESC LIMIT 5
        ];

        // Assemble context JSON
        Map<String, Object> ctx = new Map<String, Object>{
            'patient' => new Map<String, Object>{
                'age'             => calculateAge(patient.Date_of_Birth__c),
                'gender'          => patient.Gender__c,
                'bmi'             => patient.BMI__c,
                'activityLevel'   => patient.Activity_Level__c,
                'fitnessGoal'     => patient.Fitness_Goal__c,
                'bloodType'       => patient.Blood_Type__c,
                'allergies'       => patient.Allergies__c,
                'dietaryPrefs'    => patient.Dietary_Preferences__c
            },
            'medications'  => meds,
            'conditions'   => conditions,
            'history'      => history
        };
        return JSON.serialize(ctx);
    }

    private static Integer calculateAge(Date dob) {
        if (dob == null) return 0;
        Date today = Date.today();
        Integer age = today.year() - dob.year();
        if (today.month() < dob.month() ||
            (today.month() == dob.month() && today.day() < dob.day())) {
            age--;
        }
        return age;
    }
}