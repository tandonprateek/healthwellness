/**
 * MedicineEnrichmentJob
 * Queueable job that enriches Medicine__c records with AI-generated
 * nutritional and exercise impact notes after initial insert.
 *
 * Called by: MedicineBuilder.buildFromJson() after inserting medicine records.
 * Chains to: HealthPlanOrchestrator (NUTRITION step) when enrichment is done.
 */
public with sharing class MedicineEnrichmentJob
        implements Queueable, Database.AllowsCallouts {

    private Map<Id, String> medicineIdToName;
    private Id              patientId;

    public MedicineEnrichmentJob(Map<Id, String> medicineIdToName, Id patientId) {
        this.medicineIdToName = medicineIdToName;
        this.patientId        = patientId;
    }

    public void execute(QueueableContext ctx) {
        List<Medicine__c> toUpdate = new List<Medicine__c>();

        for (Id medId : medicineIdToName.keySet()) {
            String medName = medicineIdToName.get(medId);
            try {
                String impact = EinsteinPromptService.callPromptTemplatePublicAI(
                    'Medicine_Nutrition_Impact',
                    new Map<String, String>{ 'medicineName' => medName }
                );
                toUpdate.add(new Medicine__c(
                    Id                    = medId,
                    AI_Nutrition_Impact__c = impact?.left(4000)
                ));
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN,
                    'MedicineEnrichmentJob: skipping ' + medName + ' – ' + e.getMessage());
            }
        }

        if (!toUpdate.isEmpty()) update toUpdate;
    }
}