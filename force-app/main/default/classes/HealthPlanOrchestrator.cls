/**
 * HealthPlanOrchestrator
 *
 * FIXES:
 * 1. "Too many queueable jobs: 2" — each execute() now enqueues at most ONE
 *    child job. MedicineEnrichmentJob and ConditionEnrichmentJob no longer
 *    fire from MedicineBuilder/HealthConditionBuilder. Enrichment runs here.
 *
 * 2. Chain: NUTRITION → FITNESS → ENRICH → HISTORY (4 hops, 1 child each)
 */
public with sharing class HealthPlanOrchestrator
        implements Queueable, Database.AllowsCallouts {

    private Id     patientId;
    private Id     prescriptionId;
    private String planType; // NUTRITION | FITNESS | ENRICH | HISTORY

    public HealthPlanOrchestrator(Id patientId, Id prescriptionId, String planType) {
        this.patientId      = patientId;
        this.prescriptionId = prescriptionId;
        this.planType       = planType;
    }

    @InvocableMethod(label='Generate Health Plans'
                     description='Enqueues AI plan generation for a patient')
    public static void generatePlans(List<Id> prescriptionIds) {
        for (Id rxId : prescriptionIds) {
            Prescription__c rx = [SELECT Patient__c FROM Prescription__c WHERE Id = :rxId];
            System.enqueueJob(new HealthPlanOrchestrator(rx.Patient__c, rxId, 'NUTRITION'));
        }
    }

    public void execute(QueueableContext ctx) {
        try {
            if      (planType == 'NUTRITION') { runNutrition(); }
            else if (planType == 'FITNESS')   { runFitness();   }
            else if (planType == 'ENRICH')    { runEnrich();    }
            else if (planType == 'HISTORY')   { runHistory();   }
        } catch (Exception e) {
            HealthHistoryService.logError(patientId, planType, e.getMessage());
        }
    }

    // ── Steps — each enqueues exactly ONE child ──────────────────────────────

    private void runNutrition() {
        String json = EinsteinPromptService.generateNutritionPlan(patientId, prescriptionId);
        NutritionPlanBuilder.buildFromJson(json, patientId, prescriptionId);
        System.enqueueJob(new HealthPlanOrchestrator(patientId, prescriptionId, 'FITNESS'));
    }

    private void runFitness() {
        String json = EinsteinPromptService.generateFitnessPlan(patientId, prescriptionId);
        FitnessPlanBuilder.buildFromJson(json, patientId, prescriptionId);
        System.enqueueJob(new HealthPlanOrchestrator(patientId, prescriptionId, 'ENRICH'));
    }

    private void runEnrich() {
        // Medicine AI impact enrichment (moved from MedicineEnrichmentJob)
        List<Medicine__c> meds = [
            SELECT Id, Medicine_Name__c FROM Medicine__c
            WHERE Prescription__c = :prescriptionId AND Is_Active__c = true
        ];
        for (Medicine__c m : meds) {
            try {
                String impact = EinsteinPromptService.callPromptTemplatePublicAI(
                    'Medicine_Nutrition_Impact',
                    new Map<String,String>{ 'medicineName' => m.Medicine_Name__c }
                );
                update new Medicine__c(Id = m.Id,
                    AI_Nutrition_Impact__c = impact != null ? impact.left(4000) : null);
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN, 'Medicine enrich skip: ' + e.getMessage());
            }
        }

        // Condition impact enrichment (moved from ConditionEnrichmentJob)
        List<Health_Condition__c> conds = [
            SELECT Id, Condition_Name__c, ICD_10_Code__c, Is_Chronic__c, Severity__c
            FROM Health_Condition__c
            WHERE Patient__c = :patientId AND Status__c = 'Active'
        ];
        for (Health_Condition__c hc : conds) {
            try {
                String impact = EinsteinPromptService.callPromptTemplatePublicAI(
                    'Condition_Impact_Analysis',
                    new Map<String,String>{
                        'conditionName' => hc.Condition_Name__c,
                        'icd10Code'     => hc.ICD_10_Code__c    != null ? hc.ICD_10_Code__c : '',
                        'isChronic'     => String.valueOf(hc.Is_Chronic__c),
                        'severity'      => hc.Severity__c      != null ? hc.Severity__c : 'Moderate'
                    }
                );
                if (String.isNotBlank(impact)) {
                    try {
                        Map<String,Object> p = (Map<String,Object>) JSON.deserializeUntyped(impact);
                        update new Health_Condition__c(
                            Id                   = hc.Id,
                            AI_Diet_Impact__c     = p.get('dietImpact')     != null
                                                   ? String.valueOf(p.get('dietImpact')).left(4000) : null,
                            AI_Exercise_Impact__c = p.get('exerciseImpact') != null
                                                   ? String.valueOf(p.get('exerciseImpact')).left(4000) : null
                        );
                    } catch (Exception je) {
                        update new Health_Condition__c(
                            Id = hc.Id, AI_Diet_Impact__c = impact.left(4000));
                    }
                }
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN, 'Condition enrich skip: ' + e.getMessage());
            }
        }
        System.enqueueJob(new HealthPlanOrchestrator(patientId, prescriptionId, 'HISTORY'));
    }

    private void runHistory() {
        HealthHistoryService.logPlanGeneration(patientId, prescriptionId);
        HealthPrecautionAction.generatePrecautions(new List<Id>{ patientId });
        markMedicalRecordComplete();
        notifyPatient();
    }

    private void markMedicalRecordComplete() {
        try {
            List<Medical_Record__c> records = [
                SELECT Id FROM Medical_Record__c
                WHERE  Prescription__c        = :prescriptionId
                AND    AI_Analysis_Status__c != 'Complete'
                LIMIT  1
            ];
            if (!records.isEmpty()) {
                update new Medical_Record__c(
                    Id                    = records[0].Id,
                    AI_Analysis_Status__c = 'Complete'
                );
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN,
                'markMedicalRecordComplete failed: ' + e.getMessage());
        }
    }

    private void notifyPatient() {
        try {
            List<EmailTemplate> tmpl = [
                SELECT Id FROM EmailTemplate
                WHERE DeveloperName = 'Health_Plans_Ready' LIMIT 1
            ];
            if (tmpl.isEmpty()) return;
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setTargetObjectId(patientId);
            email.setTemplateId(tmpl[0].Id);
            email.setSaveAsActivity(false);
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Email notify failed: ' + e.getMessage());
        }
    }
}