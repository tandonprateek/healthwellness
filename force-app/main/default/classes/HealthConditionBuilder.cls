/**
 * HealthConditionBuilder
 * Creates or updates Health_Condition__c records when a diagnosis is
 * extracted from a prescription or entered via a medical record.
 *
 * Upsert logic:
 *   - Match on Patient__c + Condition_Name__c (case-insensitive) to avoid
 *     duplicates across multiple prescriptions.
 *   - If an Active record already exists → update severity/notes only.
 *   - If Resolved/Remission exists → reactivate and log in Health_History__c.
 *   - Otherwise → insert new record.
 *
 * Called by: MedicineBuilder.buildFromJson()
 *            HealthPlanOrchestrator (for manual condition entry via Flow)
 */
public with sharing class HealthConditionBuilder {

    // ─────────────────────────────────────────────────────────────────────────
    // PUBLIC ENTRY POINT
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Upsert a single Health_Condition__c for the given patient.
     *
     * @param patientId      Id of Patient_Profile__c
     * @param prescriptionId Id of source Prescription__c (for linkage)
     * @param conditionName  Diagnosis string from parsed prescription
     * @param icd10Code      ICD-10 code (may be null)
     * @param diagnosedBy    Doctor name (may be null)
     */
    public static void upsertCondition(
            Id     patientId,
            Id     prescriptionId,
            String conditionName,
            String icd10Code,
            String diagnosedBy) {

        if (patientId == null || String.isBlank(conditionName)) return;

        String normalisedName = conditionName.trim();

        // Query for any existing record with same patient + condition name
        List<Health_Condition__c> existing = [
            SELECT Id, Status__c, Severity__c,
                   ICD_10_Code__c, Diagnosed_By__c,
                   Condition_Notes__c, Is_Chronic__c
            FROM Health_Condition__c
            WHERE Patient__c = :patientId
            AND Condition_Name__c = :normalisedName
            LIMIT 1
        ];

        Health_Condition__c hc;
        Boolean isNew = false;

        if (!existing.isEmpty()) {
            hc = existing[0];
            // Reactivate if previously resolved
            if (hc.Status__c == 'Resolved' || hc.Status__c == 'In Remission') {
                hc.Status__c        = 'Active';
                hc.Resolution_Date__c = null;
                appendNote(hc, 'Condition reactivated from prescription on '
                    + Date.today().format());
                HealthHistoryService.logEvent(
                    patientId,
                    'Condition Reactivated',
                    normalisedName + ' reactivated via new prescription'
                );
            }
        } else {
            hc = new Health_Condition__c(
                Patient__c      = patientId,
                Condition_Name__c = normalisedName,
                Status__c       = 'Active',
                Onset_Date__c   = Date.today(),
                Is_Chronic__c   = isLikelyChronic(normalisedName)
            );
            isNew = true;
        }

        // Apply / refresh values from latest prescription
        if (String.isNotBlank(icd10Code)) {
            hc.ICD_10_Code__c = icd10Code.left(20);
        }
        if (String.isNotBlank(diagnosedBy)) {
            hc.Diagnosed_By__c = diagnosedBy.left(150);
        }
        if (String.isBlank(hc.Severity__c)) {
            hc.Severity__c = 'Moderate'; // safe default; AI enrichment updates this
        }
        hc.Medical_Record__c   = getMedicalRecordId(prescriptionId);
        hc.Requires_Monitoring__c = hc.Is_Chronic__c;

        if (isNew) {
            insert hc;
            HealthHistoryService.logEvent(
                patientId,
                'Condition Diagnosed',
                normalisedName + ' recorded from prescription'
            );
        } else {
            update hc;
        }

        // Enrichment handled by HealthPlanOrchestrator (avoids too-many-queues error)
    }

    /**
     * Bulk upsert — used by the Daily_Precaution_Scheduler flow
     * when multiple conditions need updating from a single medical record.
     */
    public static void upsertConditions(
            Id              patientId,
            Id              prescriptionId,
            List<String>    conditionNames,
            String          icd10Code,
            String          diagnosedBy) {

        if (conditionNames == null || conditionNames.isEmpty()) return;
        for (String name : conditionNames) {
            upsertCondition(patientId, prescriptionId, name, icd10Code, diagnosedBy);
        }
    }

    /**
     * Mark a condition as Resolved (called from a Flow action or LWC).
     * Invocable so it can be called directly from Flow Builder.
     */
    @InvocableMethod(label='Resolve Health Condition'
                     description='Marks a Health_Condition__c as Resolved')
    public static void resolveConditions(List<Id> conditionIds) {
        List<Health_Condition__c> toUpdate = [
            SELECT Id, Patient__c, Condition_Name__c
            FROM Health_Condition__c
            WHERE Id IN :conditionIds
        ];
        for (Health_Condition__c hc : toUpdate) {
            hc.Status__c          = 'Resolved';
            hc.Resolution_Date__c = Date.today();
        }
        if (!toUpdate.isEmpty()) update toUpdate;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PRIVATE HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Heuristic: flag conditions that are typically chronic so the AI
     * plans can apply long-term dietary/fitness adjustments.
     */
    private static Boolean isLikelyChronic(String conditionName) {
        if (String.isBlank(conditionName)) return false;
        String lower = conditionName.toLowerCase();
        List<String> chronicKeywords = new List<String>{
            'diabetes', 'hypertension', 'hypertensive',
            'asthma', 'copd', 'arthritis', 'thyroid',
            'hypothyroid', 'hyperthyroid', 'cholesterol',
            'hyperlipidemia', 'obesity', 'epilepsy',
            'parkinson', 'alzheimer', 'depression', 'anxiety',
            'psoriasis', 'crohn', 'colitis', 'lupus',
            'fibromyalgia', 'chronic kidney', 'ckd',
            'heart failure', 'atrial', 'anemia', 'anaemia'
        };
        for (String kw : chronicKeywords) {
            if (lower.contains(kw)) return true;
        }
        return false;
    }

    private static void appendNote(Health_Condition__c hc, String note) {
        if (String.isBlank(hc.Condition_Notes__c)) {
            hc.Condition_Notes__c = note;
        } else {
            hc.Condition_Notes__c = hc.Condition_Notes__c + '\n' + note;
        }
    }

    private static Id getMedicalRecordId(Id prescriptionId) {
        try {
            return [
                SELECT Id FROM Medical_Record__c
                WHERE Prescription__c = :prescriptionId LIMIT 1
            ].Id;
        } catch (Exception e) {
            return null;
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INNER QUEUEABLE — AI enrichment of condition impact notes
    // ─────────────────────────────────────────────────────────────────────────

    private class ConditionEnrichmentJob implements Queueable, Database.AllowsCallouts {

        private Id conditionId;
        private Id patientId;

        public ConditionEnrichmentJob(Id conditionId, Id patientId) {
            this.conditionId = conditionId;
            this.patientId   = patientId;
        }

        public void execute(QueueableContext ctx) {
            try {
                Health_Condition__c hc = [
                    SELECT Id, Condition_Name__c, ICD_10_Code__c,
                           Is_Chronic__c, Severity__c
                    FROM Health_Condition__c WHERE Id = :conditionId LIMIT 1
                ];

                // Call Einstein to get diet/exercise impact for this condition
                String impact = EinsteinPromptService.callPromptTemplatePublicAI(
                    'Condition_Impact_Analysis',
                    new Map<String, String>{
                        'conditionName' => hc.Condition_Name__c,
                        'icd10Code'     => hc.ICD_10_Code__c != null ? hc.ICD_10_Code__c : '',
                        'isChronic'     => String.valueOf(hc.Is_Chronic__c),
                        'severity'      => hc.Severity__c != null ? hc.Severity__c : 'Moderate'
                    }
                );

                // Parse diet/exercise impact from JSON response
                try {
                    Map<String, Object> parsed =
                        (Map<String, Object>) JSON.deserializeUntyped(impact);
                    hc.AI_Diet_Impact__c     = truncate(
                        (String) parsed.get('dietImpact'), 4000);
                    hc.AI_Exercise_Impact__c = truncate(
                        (String) parsed.get('exerciseImpact'), 4000);
                    update hc;
                } catch (Exception e) {
                    // Store raw if JSON parse fails
                    hc.AI_Diet_Impact__c = truncate(impact, 4000);
                    update hc;
                }

            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR,
                    'ConditionEnrichmentJob failed: ' + e.getMessage());
            }
        }

        private String truncate(String s, Integer maxLen) {
            if (s == null) return null;
            return s.length() > maxLen ? s.left(maxLen) : s;
        }
    }
}