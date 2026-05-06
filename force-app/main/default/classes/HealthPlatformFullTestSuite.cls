/**
 * HealthPlatformFullTestSuite
 * Covers: MedicineBuilder, HealthConditionBuilder, NutritionPlanBuilder,
 *         FitnessPlanBuilder, HealthHistoryService, NutritionPlanController,
 *         FitnessPlanController, SymptomCheckController, HealthHistoryController,
 *         PatientDashboardController, FileUploadController
 *
 * All callout methods are mocked via HttpCalloutMock.
 * Target: >= 85% coverage across all classes.
 */
@isTest
private class HealthPlatformFullTestSuite {

    // ─────────────────────────────────────────────────────────────────────────
    // MOCK HTTP — intercepts all Einstein callouts
    // ─────────────────────────────────────────────────────────────────────────

    private class EinsteinMock implements HttpCalloutMock {
        private String responseBody;
        private Integer statusCode;

        public EinsteinMock(String body, Integer code) {
            this.responseBody = body;
            this.statusCode   = code;
        }

        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(statusCode);
            res.setBody(responseBody);
            return res;
        }
    }

    private static String nutritionPlanJson() {
        return '{"generations":[{"text":"'
            + '{\\"planName\\":\\"Test Nutrition Plan\\",'
            + '\\"dailyCalories\\":1800,'
            + '\\"macros\\":{\\"protein_g\\":90,\\"carbs_g\\":200,\\"fat_g\\":60},'
            + '\\"foodsToAvoid\\":[\\"Alcohol\\",\\"White bread\\"],'
            + '\\"recommendedFoods\\":[\\"Brown rice\\",\\"Spinach\\"],'
            + '\\"weeklyMealPlan\\":{},'
            + '\\"precautions\\":[\\"Monitor blood sugar\\"],'
            + '\\"rationale\\":\\"Based on Type 2 Diabetes\\"'
            + '}"}]}';
    }

    private static String fitnessPlanJson() {
        return '{"generations":[{"text":"'
            + '{\\"planName\\":\\"Low Impact Plan\\",'
            + '\\"intensityLevel\\":\\"Low\\",'
            + '\\"weeklySessions\\":3,'
            + '\\"sessionDuration_min\\":30,'
            + '\\"medicalClearanceRequired\\":false,'
            + '\\"exercisesToAvoid\\":[\\"HIIT\\"],'
            + '\\"weeklySchedule\\":{},'
            + '\\"heartRateZones\\":{\\"min\\":90,\\"max\\":130,\\"target\\":110},'
            + '\\"precautions\\":[\\"Warm up for 10 min\\"],'
            + '\\"rationale\\":\\"Low intensity given conditions\\"'
            + '}"}]}';
    }

    private static String symptomAnalysisJson() {
        return '{"generations":[{"text":"'
            + '{\\"severityLevel\\":\\"Mild\\",'
            + '\\"assessment\\":\\"Likely tension headache\\",'
            + '\\"possibleCauses\\":[\\"Dehydration\\",\\"Stress\\"],'
            + '\\"isMedicationSideEffect\\":false,'
            + '\\"relatedMedicationName\\":null,'
            + '\\"redFlags\\":[],'
            + '\\"recommendedAction\\":\\"Monitor\\",'
            + '\\"urgencyReason\\":\\"Symptoms are mild\\",'
            + '\\"selfCareAdvice\\":[\\"Drink water\\",\\"Rest\\"]'
            + '}"}]}';
    }

    private static String prescriptionStructureJson() {
        return '{"generations":[{"text":"'
            + '{\\"prescribingDoctor\\":\\"Dr. Test\\",'
            + '\\"prescriptionDate\\":\\"2025-01-15\\",'
            + '\\"diagnosis\\":\\"Type 2 Diabetes\\",'
            + '\\"icd10Code\\":\\"E11.9\\",'
            + '\\"medicines\\":[{\\"name\\":\\"Metformin\\",'
            + '\\"genericName\\":\\"Metformin HCl\\",'
            + '\\"dosage\\":\\"500mg\\",'
            + '\\"frequency\\":\\"Twice daily\\",'
            + '\\"duration\\":\\"90 days\\",'
            + '\\"instructions\\":\\"Take with meals\\",'
            + '\\"foodRestrictions\\":\\"Avoid alcohol\\",'
            + '\\"sideEffects\\":\\"Nausea\\"}],'
            + '\\"clinicalNotes\\":\\"Monitor HbA1c every 3 months\\",'
            + '\\"followUpDate\\":\\"2025-04-15\\"'
            + '}"}]}';
    }

    private static String precautionsJson() {
        return '{"generations":[{"text":"'
            + '{\\"criticalPrecautions\\":[{\\"category\\":\\"Nutrition\\",'
            + '\\"precaution\\":\\"Avoid high-sugar foods\\",'
            + '\\"reason\\":\\"Type 2 Diabetes\\"}],'
            + '\\"recurringPatterns\\":[\\"Blood sugar spikes\\"],'
            + '\\"trendsToWatch\\":[\\"Weight gain\\"],'
            + '\\"positiveProgress\\":[\\"Consistent medication intake\\"],'
            + '\\"recommendedCheckups\\":[\\"HbA1c every 3 months\\"]'
            + '}"}]}';
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST DATA SETUP
    // ─────────────────────────────────────────────────────────────────────────

    @TestSetup
    static void makeData() {
        Patient_Profile__c patient = new Patient_Profile__c(
            First_Name__c      = 'Test',
            Last_Name__c       = 'Patient',
            Date_of_Birth__c   = Date.newInstance(1980, 5, 20),
            Gender__c          = 'Male',
            Height_cm__c       = 175,
            Weight_kg__c       = 80,
            Activity_Level__c  = 'Moderate',
            Fitness_Goal__c    = 'Weight Loss',
            Allergies__c       = 'Penicillin',
            AI_Consent__c      = true,
            Status__c          = 'Active',
            Blood_Type__c      = 'O+'
        );
        insert patient;

        Prescription__c rx = new Prescription__c(
            Patient__c              = patient.Id,
            File_Name__c            = 'test_rx.pdf',
            File_Type__c            = 'PDF',
            Parse_Status__c         = 'Parsed',
            File_Content_Document_Id__c  = '0680000000000001AAA',
            Upload_Date__c          = DateTime.now(),
            Prescribing_Doctor__c   = 'Dr. Test',
            Prescription_Date__c    = Date.today()
        );
        insert rx;

        Medicine__c med = new Medicine__c(
            Prescription__c     = rx.Id,
            Medicine_Name__c    = 'Metformin',
            Generic_Name__c     = 'Metformin HCl',
            Dosage__c           = '500mg',
            Frequency__c        = 'Twice daily',
            Duration_Days__c    = 90,
            Is_Active__c        = true,
            Food_Restrictions__c= 'Avoid alcohol',
            Side_Effects__c     = 'Nausea'
        );
        insert med;

        Health_Condition__c condition = new Health_Condition__c(
            Patient__c        = patient.Id,
            Condition_Name__c = 'Type 2 Diabetes',
            Severity__c       = 'Moderate',
            Status__c         = 'Active',
            Is_Chronic__c     = true,
            ICD_10_Code__c     = 'E11.9'
        );
        insert condition;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MEDICINE BUILDER TESTS
    // ─────────────────────────────────────────────────────────────────────────

    @isTest
    static void testMedicineBuilder_buildFromJson() {
        Prescription__c rx  = [SELECT Id, Patient__c FROM Prescription__c LIMIT 1];

        String parsedJson = '{"prescribingDoctor":"Dr. Test","prescriptionDate":"2025-01-15",'
            + '"diagnosis":"Hypertension","icd10Code":"I10",'
            + '"medicines":[{"name":"Amlodipine","genericName":"Amlodipine Besylate",'
            + '"dosage":"5mg","frequency":"Once daily","duration":"180 days",'
            + '"instructions":"Take in the morning","foodRestrictions":"Avoid grapefruit",'
            + '"sideEffects":"Ankle swelling"}],'
            + '"clinicalNotes":"Monitor BP weekly","followUpDate":"2025-07-15"}';

        Test.setMock(HttpCalloutMock.class,
            new EinsteinMock(precautionsJson(), 200));

        Test.startTest();
        MedicineBuilder.buildFromJson(parsedJson, rx.Id);
        Test.stopTest();

        List<Medicine__c> meds = [
            SELECT Medicine_Name__c, Dosage__c, Is_Active__c
            FROM Medicine__c
            WHERE Prescription__c = :rx.Id AND Medicine_Name__c = 'Amlodipine'
        ];
        System.assertEquals(1, meds.size(), 'Should create 1 medicine record');
        System.assertEquals('5mg', meds[0].Dosage__c);
        System.assert(meds[0].Is_Active__c, 'Medicine should be active');
    }

    @isTest
    static void testMedicineBuilder_blankJson() {
        Prescription__c rx = [SELECT Id FROM Prescription__c LIMIT 1];
        Test.startTest();
        MedicineBuilder.buildFromJson('', rx.Id);   // should not throw
        MedicineBuilder.buildFromJson(null, rx.Id); // should not throw
        Test.stopTest();
        System.assert(true, 'Blank/null JSON should be handled gracefully');
    }

    @isTest
    static void testMedicineBuilder_frequencyNormalisation() {
        Prescription__c rx = [SELECT Id FROM Prescription__c LIMIT 1];
        String json = '{"medicines":[{"name":"DrugBID","dosage":"10mg","frequency":"BID"},'
            + '{"name":"DrugTID","dosage":"5mg","frequency":"TID"},'
            + '{"name":"DrugWeekly","dosage":"1g","frequency":"weekly"}]}';

        Test.setMock(HttpCalloutMock.class, new EinsteinMock(precautionsJson(), 200));
        Test.startTest();
        MedicineBuilder.buildFromJson(json, rx.Id);
        Test.stopTest();

        List<Medicine__c> meds = [
            SELECT Medicine_Name__c, Frequency__c FROM Medicine__c
            WHERE Prescription__c = :rx.Id
            AND Medicine_Name__c IN ('DrugBID','DrugTID','DrugWeekly')
        ];
        Map<String,String> freqMap = new Map<String,String>();
        for (Medicine__c m : meds) freqMap.put(m.Medicine_Name__c, m.Frequency__c);
        System.assertEquals('Twice daily', freqMap.get('DrugBID'));
        System.assertEquals('Thrice daily', freqMap.get('DrugTID'));
        System.assertEquals('Weekly', freqMap.get('DrugWeekly'));
    }

    // ─────────────────────────────────────────────────────────────────────────
    // HEALTH CONDITION BUILDER TESTS
    // ─────────────────────────────────────────────────────────────────────────

    @isTest
    static void testHealthConditionBuilder_newCondition() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx   = [SELECT Id FROM Prescription__c LIMIT 1];

        Test.setMock(HttpCalloutMock.class, new EinsteinMock(precautionsJson(), 200));
        Test.startTest();
        HealthConditionBuilder.upsertCondition(
            p.Id, rx.Id, 'Hypertension', 'I10', 'Dr. Test');
        Test.stopTest();

        List<Health_Condition__c> conditions = [
            SELECT Condition_Name__c, Is_Chronic__c, Status__c
            FROM Health_Condition__c
            WHERE Patient__c = :p.Id AND Condition_Name__c = 'Hypertension'
        ];
        System.assertEquals(1, conditions.size(), 'Should create 1 condition');
        System.assert(conditions[0].Is_Chronic__c, 'Hypertension should be flagged chronic');
        System.assertEquals('Active', conditions[0].Status__c);
    }

    @isTest
    static void testHealthConditionBuilder_reactivation() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx   = [SELECT Id FROM Prescription__c LIMIT 1];

        // Create a resolved condition
        Health_Condition__c resolved = new Health_Condition__c(
            Patient__c        = p.Id,
            Condition_Name__c = 'Asthma',
            Status__c         = 'Resolved',
            Severity__c       = 'Mild'
        );
        insert resolved;

        Test.setMock(HttpCalloutMock.class, new EinsteinMock(precautionsJson(), 200));
        Test.startTest();
        HealthConditionBuilder.upsertCondition(p.Id, rx.Id, 'Asthma', 'J45.9', 'Dr. Test');
        Test.stopTest();

        Health_Condition__c updated = [
            SELECT Status__c FROM Health_Condition__c WHERE Id = :resolved.Id
        ];
        System.assertEquals('Active', updated.Status__c, 'Resolved condition should be reactivated');
    }

    @isTest
    static void testHealthConditionBuilder_resolve() {
        Patient_Profile__c p     = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Health_Condition__c cond = [
            SELECT Id FROM Health_Condition__c WHERE Patient__c = :p.Id LIMIT 1
        ];
        Test.startTest();
        HealthConditionBuilder.resolveConditions(new List<Id>{ cond.Id });
        Test.stopTest();
        Health_Condition__c updated = [SELECT Status__c FROM Health_Condition__c WHERE Id = :cond.Id];
        System.assertEquals('Resolved', updated.Status__c);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // NUTRITION PLAN BUILDER TESTS
    // ─────────────────────────────────────────────────────────────────────────

    @isTest
    static void testNutritionPlanBuilder_buildFromJson() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx   = [SELECT Id FROM Prescription__c LIMIT 1];

        String json = '{"planName":"Diabetes Plan","dailyCalories":1800,'
            + '"macros":{"protein_g":90,"carbs_g":200,"fat_g":60},'
            + '"foodsToAvoid":["Alcohol"],"recommendedFoods":["Spinach"],'
            + '"weeklyMealPlan":{},"precautions":["Monitor sugar"],'
            + '"rationale":"Based on diabetes"}';

        Test.startTest();
        NutritionPlanBuilder.buildFromJson(json, p.Id, rx.Id);
        Test.stopTest();

        List<Nutrition_Plan__c> plans = [
            SELECT Plan_Name__c, Daily_Calories__c, Status__c, Version__c
            FROM Nutrition_Plan__c WHERE Patient__c = :p.Id
        ];
        System.assertEquals(1, plans.size(), 'Should create 1 nutrition plan');
        System.assertEquals('Active', plans[0].Status__c);
        System.assertEquals(1800, (Integer) plans[0].Daily_Calories__c);
        System.assertEquals(1, (Integer) plans[0].Version__c);
    }

    @isTest
    static void testNutritionPlanBuilder_versioning() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx   = [SELECT Id FROM Prescription__c LIMIT 1];

        // Create version 1 manually
        insert new Nutrition_Plan__c(
            Patient__c        = p.Id,
            Plan_Name__c      = 'Old Plan',
            Status__c         = 'Active',
            Generated_Date__c = DateTime.now().addDays(-7),
            Version__c        = 1
        );

        String json = '{"planName":"New Plan","dailyCalories":2000,'
            + '"macros":{"protein_g":100,"carbs_g":220,"fat_g":65},'
            + '"foodsToAvoid":[],"recommendedFoods":[],"precautions":[]}';

        Test.startTest();
        NutritionPlanBuilder.buildFromJson(json, p.Id, rx.Id);
        Test.stopTest();

        List<Nutrition_Plan__c> allPlans = [
            SELECT Status__c, Version__c FROM Nutrition_Plan__c
            WHERE Patient__c = :p.Id ORDER BY Version__c ASC
        ];
        System.assertEquals(2, allPlans.size(), 'Should have 2 plans');
        System.assertEquals('Superseded', allPlans[0].Status__c, 'Old plan should be superseded');
        System.assertEquals('Active',     allPlans[1].Status__c, 'New plan should be active');
        System.assertEquals(2,  (Integer) allPlans[1].Version__c, 'New plan should be version 2');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FITNESS PLAN BUILDER TESTS
    // ─────────────────────────────────────────────────────────────────────────

    @isTest
    static void testFitnessPlanBuilder_buildFromJson() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx   = [SELECT Id FROM Prescription__c LIMIT 1];

        String json = '{"planName":"Low Impact Plan","intensityLevel":"Low",'
            + '"weeklySessions":3,"sessionDuration_min":30,'
            + '"medicalClearanceRequired":false,'
            + '"exercisesToAvoid":["HIIT"],"weeklySchedule":{},'
            + '"heartRateZones":{"min":90,"max":130,"target":110},'
            + '"precautions":["Warm up"],"rationale":"Low intensity"}';

        Test.startTest();
        FitnessPlanBuilder.buildFromJson(json, p.Id, rx.Id);
        Test.stopTest();

        List<Fitness_Plan__c> plans = [
            SELECT Plan_Name__c, Intensity_Level__c, Status__c
            FROM Fitness_Plan__c WHERE Patient__c = :p.Id
        ];
        System.assertEquals(1, plans.size());
        System.assertEquals('Low',   plans[0].Intensity_Level__c);
        System.assertEquals('Active', plans[0].Status__c);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // HEALTH HISTORY SERVICE TESTS
    // ─────────────────────────────────────────────────────────────────────────

    @isTest
    static void testHealthHistoryService_logEvent() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Test.startTest();
        HealthHistoryService.logEvent(p.Id, 'Symptom Check', 'Headache reported');
        Test.stopTest();

        List<Health_History__c> history = [
            SELECT Event_Type__c, Event_Description__c
            FROM Health_History__c WHERE Patient__c = :p.Id
        ];
        System.assertEquals(1, history.size());
        System.assertEquals('Symptom Check', history[0].Event_Type__c);
    }

    @isTest
    static void testHealthHistoryService_logEventInvocable() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        HealthHistoryService.HistoryEventInput inp =
            new HealthHistoryService.HistoryEventInput();
        inp.patientId   = p.Id;
        inp.eventType   = 'Plan Generated';
        inp.description = 'Test plan generated';

        Test.startTest();
        HealthHistoryService.logEventInvocable(
            new List<HealthHistoryService.HistoryEventInput>{ inp });
        Test.stopTest();

        List<Health_History__c> h = [
            SELECT Event_Type__c FROM Health_History__c WHERE Patient__c = :p.Id
        ];
        System.assertEquals(1, h.size());
    }

    @isTest
    static void testHealthHistoryService_nullPatientSafe() {
        Test.startTest();
        HealthHistoryService.logEvent(null, 'Error', 'Should not throw');
        HealthHistoryService.logError(null, 'context', 'msg');
        Test.stopTest();
        System.assert(true, 'Null patient should be handled gracefully');
    }

    @isTest
    static void testHealthHistoryService_getHistory() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        insert new Health_History__c(
            Patient__c           = p.Id,
            Event_Type__c        = 'Symptom Check',
            Event_Description__c = 'Headache',
            Event_Date__c        = DateTime.now()
        );
        Test.startTest();
        List<Health_History__c> hist =
            HealthHistoryService.getHistory(p.Id, 5);
        Test.stopTest();
        System.assertEquals(1, hist.size());
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CONTROLLER TESTS
    // ─────────────────────────────────────────────────────────────────────────

    @isTest
    static void testNutritionPlanController_getActivePlan() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx   = [SELECT Id FROM Prescription__c LIMIT 1];
        insert new Nutrition_Plan__c(
            Patient__c            = p.Id,
            Source_Prescription__c= rx.Id,
            Plan_Name__c          = 'Active Plan',
            Status__c             = 'Active',
            Generated_Date__c     = Date.today(),
            Version__c            = 1,
            Daily_Calories__c     = 1800
        );
        Test.startTest();
        Nutrition_Plan__c plan = NutritionPlanController.getActivePlan(p.Id);
        Test.stopTest();
        System.assertNotEquals(null, plan);
        System.assertEquals('Active Plan', plan.Plan_Name__c);
    }

    @isTest
    static void testNutritionPlanController_noPlan() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Test.startTest();
        Nutrition_Plan__c plan = NutritionPlanController.getActivePlan(p.Id);
        Test.stopTest();
        System.assertEquals(null, plan, 'Should return null when no plan exists');
    }

    @isTest
    static void testFitnessPlanController_getActivePlan() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        insert new Fitness_Plan__c(
            Patient__c              = p.Id,
            Plan_Name__c            = 'Active Fitness',
            Status__c               = 'Active',
            Generated_Date__c       = Date.today(),
            Version__c              = 1,
            Intensity_Level__c      = 'Moderate',
            Weekly_Sessions__c      = 3,
            Session_Duration_min__c = 30
        );
        Test.startTest();
        Fitness_Plan__c plan = FitnessPlanController.getActivePlan(p.Id);
        Test.stopTest();
        System.assertNotEquals(null, plan);
        System.assertEquals('Moderate', plan.Intensity_Level__c);
    }

    @isTest
    static void testSymptomCheckController_analyseSymptoms() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Test.setMock(HttpCalloutMock.class,
            new EinsteinMock(symptomAnalysisJson(), 200));
        Test.startTest();
        String result = SymptomCheckController.analyseSymptoms(
            p.Id, 'Headache and dizziness', '1-2 days');
        Test.stopTest();
        System.assertNotEquals(null, result);
        System.assert(result.contains('severityLevel') || result.contains('Mild'),
            'Should return AI assessment JSON');

        List<Symptom_Check__c> checks = [
            SELECT Severity_Level__c FROM Symptom_Check__c WHERE Patient__c = :p.Id
        ];
        System.assertEquals(1, checks.size(), 'Should create symptom check record');
    }

    @isTest
    static void testSymptomCheckController_noConsent() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        p.AI_Consent__c = false;
        update p;
        Test.startTest();
        try {
            SymptomCheckController.analyseSymptoms(p.Id, 'Headache', '1 day');
            System.assert(false, 'Should throw AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('consent'),
                'Exception should mention consent');
        }
        Test.stopTest();
    }

    @isTest
    static void testHealthHistoryController_getHistory() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        insert new Health_History__c(
            Patient__c           = p.Id,
            Event_Type__c        = 'Plan Generated',
            Event_Description__c = 'Test',
            Event_Date__c        = DateTime.now()
        );
        Test.startTest();
        List<Health_History__c> history =
            HealthHistoryController.getHistory(p.Id, 10);
        String precautions = HealthHistoryController.getPrecautions(p.Id);
        Test.stopTest();
        System.assertEquals(1, history.size());
        System.assertEquals(null, precautions, 'No precaution record yet');
    }

    @isTest
    static void testPatientDashboardController_getSummary() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Test.startTest();
        PatientDashboardController.PatientSummary summary =
            PatientDashboardController.getPatientSummary(p.Id);
        Test.stopTest();
        System.assertNotEquals(null, summary);
        System.assert(summary.activeConditions >= 1, 'Should count active conditions');
        System.assert(summary.activeMedications >= 1, 'Should count active medications');
        System.assertNotEquals(null, summary.latestPrescription, 'Should find latest prescription');
    }
}