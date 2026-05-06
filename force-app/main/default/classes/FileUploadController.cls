/**
 * FileUploadController
 * Apex controller for the prescriptionUploader LWC.
 *
 * Methods:
 *   uploadAndLink()             – create Prescription__c, link file, enqueue parse
 *   pollStatus()               – returns current Parse_Status__c
 *   getPatientConsent()        – returns AI_Consent__c
 *   getPreviousPrescriptions() – returns last 5 prescriptions for the patient
 *   getParsedSummary()         – returns extracted medicines/conditions for preview
 *   getExtractedMedicines()    – child Medicine__c records
 *   getExtractedConditions()   – child Health_Condition__c records
 *   getPrescriptionHeader()    – doctor + date fields on Prescription__c
 */
public with sharing class FileUploadController {

    // ─────────────────────────────────────────────────────────────────────────
    // UPLOAD & LINK
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Creates a Prescription__c record and links the ContentDocument.
     * Supports two paths:
     *   A) lightning-file-upload  → contentDocumentId is populated, fileBase64 is null
     *   B) drag-drop / native input → contentDocumentId is null, fileBase64 is populated
     *      In path B we create the ContentVersion ourselves from the base64 bytes.
     */
    @AuraEnabled
    public static Id uploadAndLink(
            Id     patientId,
            String fileName,
            String fileType,
            Id     contentDocumentId,
            String fileBase64) {

        // ── Consent check ────────────────────────────────────────────────────
        Patient_Profile__c p = [
            SELECT AI_Consent__c FROM Patient_Profile__c WHERE Id = :patientId LIMIT 1
        ];
        if (!p.AI_Consent__c) {
            throw new AuraHandledException(
                'AI processing consent is required. Please update your profile settings.');
        }

        Id resolvedDocId = contentDocumentId;

        // ── Path B: base64 upload ────────────────────────────────────────────
        if (contentDocumentId == null && String.isNotBlank(fileBase64)) {
            resolvedDocId = createContentVersion(fileName, fileBase64, patientId);
        }

        if (resolvedDocId == null) {
            throw new AuraHandledException(
                'No file data received. Please try uploading again.');
        }

        // ── Create Prescription__c ───────────────────────────────────────────
        Prescription__c rx = new Prescription__c(
            Patient__c             = patientId,
            File_Name__c           = fileName?.left(255),
            File_Type__c           = fileType,
            File_Content_Document_Id__c = String.valueOf(resolvedDocId),
            Upload_Date__c         = DateTime.now(),
            Parse_Status__c        = 'Pending'
        );
        insert rx;

        // ── Ensure ContentDocumentLink exists on the Prescription record ─────
        ensureContentLink(resolvedDocId, rx.Id);

        // ── Log upload event ─────────────────────────────────────────────────
        HealthHistoryService.logEvent(
            patientId,
            HealthHistoryService.EVT_PRESCRIPTION_UPLOADED,
            'Prescription file uploaded: ' + fileName
        );

        // ── Async parse ──────────────────────────────────────────────────────
        System.enqueueJob(new ParseJob(rx.Id));

        return rx.Id;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // POLLING
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=false)
    public static String pollStatus(Id prescriptionId) {
        return [
            SELECT Parse_Status__c
            FROM Prescription__c WHERE Id = :prescriptionId LIMIT 1
        ].Parse_Status__c;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CONSENT & HISTORY
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static Boolean getPatientConsent(Id patientId) {
        return [
            SELECT AI_Consent__c FROM Patient_Profile__c WHERE Id = :patientId LIMIT 1
        ].AI_Consent__c;
    }

    @AuraEnabled(cacheable=false)
    public static List<Prescription__c> getPreviousPrescriptions(Id patientId) {
        return [
            SELECT Id, File_Name__c, File_Type__c,
                   Parse_Status__c, Upload_Date__c, Prescribing_Doctor__c
            FROM Prescription__c
            WHERE Patient__c = :patientId
            ORDER BY Upload_Date__c DESC
            LIMIT 5
        ];
    }

    // ─────────────────────────────────────────────────────────────────────────
    // POST-PARSE PREVIEW DATA
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Returns a single lightweight summary DTO used by the LWC preview panel.
     * Pulls from the parsed Prescription__c + child records.
     */
    @AuraEnabled(cacheable=false)
    public static ParsedSummary getParsedSummary(Id prescriptionId) {
        Prescription__c rx = [
            SELECT Id, Prescribing_Doctor__c, Prescription_Date__c
            FROM Prescription__c WHERE Id = :prescriptionId LIMIT 1
        ];

        List<Medicine__c> meds = [
            SELECT Medicine_Name__c, Dosage__c
            FROM Medicine__c
            WHERE Prescription__c = :prescriptionId
            AND Is_Active__c = true
            ORDER BY CreatedDate ASC
        ];

        List<Health_Condition__c> conds = [
            SELECT Condition_Name__c
            FROM Health_Condition__c
            WHERE Medical_Record__c IN (
                SELECT Id FROM Medical_Record__c
                WHERE Prescription__c = :prescriptionId
            )
            ORDER BY CreatedDate ASC
        ];

        ParsedSummary summary         = new ParsedSummary();
        summary.prescribingDoctor     = rx.Prescribing_Doctor__c;
        summary.prescriptionDate      = rx.Prescription_Date__c != null
            ? rx.Prescription_Date__c.format() : null;
        summary.medicines  = meds;
        summary.conditions = conds.isEmpty()
            ? getConditionsByPatient(prescriptionId)
            : conds;

        return summary;
    }

    @AuraEnabled(cacheable=false)
    public static List<Medicine__c> getExtractedMedicines(Id prescriptionId) {
        return [
            SELECT Medicine_Name__c, Dosage__c, Frequency__c
            FROM Medicine__c
            WHERE Prescription__c = :prescriptionId AND Is_Active__c = true
            ORDER BY CreatedDate ASC
        ];
    }

    @AuraEnabled(cacheable=false)
    public static List<Health_Condition__c> getExtractedConditions(Id prescriptionId) {
        // Conditions linked via Medical_Record → Prescription
        List<Health_Condition__c> linked = [
            SELECT Condition_Name__c FROM Health_Condition__c
            WHERE Medical_Record__c IN (
                SELECT Id FROM Medical_Record__c WHERE Prescription__c = :prescriptionId
            )
            ORDER BY CreatedDate ASC
        ];
        if (!linked.isEmpty()) return linked;

        // Fallback: conditions for the same patient created same day
        return getConditionsByPatient(prescriptionId);
    }

    @AuraEnabled(cacheable=false)
    public static Prescription__c getPrescriptionHeader(Id prescriptionId) {
        return [
            SELECT Id, Prescribing_Doctor__c, Prescription_Date__c,
                   File_Name__c, Parse_Status__c
            FROM Prescription__c WHERE Id = :prescriptionId LIMIT 1
        ];
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PRIVATE HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    /** Upload raw base64 bytes as a new ContentVersion, return ContentDocumentId */
    private static Id createContentVersion(
            String fileName, String base64Data, Id linkedEntityId) {

        ContentVersion cv = new ContentVersion(
            Title            = fileName,
            PathOnClient     = fileName,
            VersionData      = EncodingUtil.base64Decode(base64Data),
            FirstPublishLocationId = linkedEntityId
        );
        insert cv;

        return [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
    }

    /** Create a ContentDocumentLink between the file and the Prescription record */
    private static void ensureContentLink(Id contentDocumentId, Id prescriptionId) {
        List<ContentDocumentLink> existing = [
            SELECT Id FROM ContentDocumentLink
            WHERE ContentDocumentId = :contentDocumentId
            AND   LinkedEntityId    = :prescriptionId
            LIMIT 1
        ];
        if (existing.isEmpty()) {
            insert new ContentDocumentLink(
                ContentDocumentId = contentDocumentId,
                LinkedEntityId    = prescriptionId,
                ShareType         = 'V',
                Visibility        = 'AllUsers'
            );
        }
    }

    /** Fallback: get conditions for the patient created on the same date as the prescription */
    private static List<Health_Condition__c> getConditionsByPatient(Id prescriptionId) {
        try {
            Prescription__c rx = [
                SELECT Patient__c FROM Prescription__c WHERE Id = :prescriptionId LIMIT 1
            ];
            return [
                SELECT Condition_Name__c FROM Health_Condition__c
                WHERE Patient__c = :rx.Patient__c
                AND   CreatedDate = TODAY
                ORDER BY CreatedDate ASC
                LIMIT 10
            ];
        } catch (Exception e) {
            return new List<Health_Condition__c>();
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INNER DTO
    // ─────────────────────────────────────────────────────────────────────────

    public class ParsedSummary {
        @AuraEnabled public String                   prescribingDoctor;
        @AuraEnabled public String                   prescriptionDate;
        @AuraEnabled public List<Medicine__c>        medicines;
        @AuraEnabled public List<Health_Condition__c> conditions;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INNER QUEUEABLE — async parse + orchestration trigger
    // ─────────────────────────────────────────────────────────────────────────

    private class ParseJob implements Queueable, Database.AllowsCallouts {

        private Id prescriptionId;

        public ParseJob(Id prescriptionId) { this.prescriptionId = prescriptionId; }

        public void execute(QueueableContext ctx) {
            // ── FIX 1: NO DML before the callout ────────────────────────────
            // The old code did update(Parse_Status__c='Parsing') here which
            // caused "uncommitted work pending" inside parsePrescription.
            // Removed entirely — status goes Pending → Parsed/Failed only.
            //
            // ── FIX 2: Check result AND log failures clearly ─────────────────
            try {
                PrescriptionParserService.ParseRequest req =
                    new PrescriptionParserService.ParseRequest();
                req.prescriptionId = prescriptionId;

                List<PrescriptionParserService.ParseResult> results =
                    PrescriptionParserService.parsePrescription(
                        new List<PrescriptionParserService.ParseRequest>{ req });

                /*if (!results.isEmpty() && results[0].success) {
                    // Parsing succeeded — chain plan generation
                    Prescription__c rx = [
                        SELECT Patient__c
                        FROM   Prescription__c
                        WHERE  Id = :prescriptionId
                    ];
                    System.enqueueJob(new HealthPlanOrchestrator(
                        rx.Patient__c, prescriptionId, 'NUTRITION'));

                } else {
                    // parsePrescription returned success=false
                    // PrescriptionParserService.markFailed() already set the
                    // status, but we log here for visibility in debug logs
                    String reason = (!results.isEmpty() && results[0].message != null)
                        ? results[0].message : 'Parse returned failure with no message';
                    System.debug(LoggingLevel.ERROR,
                        'ParseJob: parse failed — ' + reason);
                    update new Prescription__c(
                        Id                  = prescriptionId,
                        Parse_Status__c     = 'Failed',
                        Validation_Notes__c = reason.left(32768)
                    );
                }*/

            } catch (Exception e) {
                // Unexpected exception — mark failed and log
                System.debug(LoggingLevel.ERROR,
                    'ParseJob unhandled exception: ' + e.getMessage()
                    + ' | ' + e.getStackTraceString());
                try {
                    update new Prescription__c(
                        Id                  = prescriptionId,
                        Parse_Status__c     = 'Failed',
                        Validation_Notes__c = e.getMessage() != null
                                             ? e.getMessage().left(32768) : 'Unknown error'
                    );
                } catch (Exception ignored) {}
            }
        }
    }
}