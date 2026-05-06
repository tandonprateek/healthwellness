/**
 * MedicineBuilder
 * Deserialises the structured JSON produced by EinsteinPromptService
 * (via the Structure_Prescription_Text prompt template) and upserts
 * Medicine__c child records under a Prescription__c parent.
 *
 * Also triggers HealthConditionBuilder to create/update
 * Health_Condition__c records when a diagnosis is present in the JSON.
 *
 * Called by: PrescriptionParserService (after PDF/Excel parse)
 *
 * JSON input shape (from Structure_Prescription_Text prompt):
 * {
 *   "prescribingDoctor": "Dr. Jane Smith",
 *   "prescriptionDate":  "2025-03-10",
 *   "diagnosis":         "Type 2 Diabetes",
 *   "icd10Code":         "E11.9",
 *   "medicines": [
 *     {
 *       "name":             "Metformin",
 *       "genericName":      "Metformin Hydrochloride",
 *       "dosage":           "500mg",
 *       "frequency":        "Twice daily",
 *       "duration":         "90 days",
 *       "instructions":     "Take with meals",
 *       "foodRestrictions": "Avoid alcohol",
 *       "sideEffects":      "Nausea, diarrhoea"
 *     }
 *   ],
 *   "clinicalNotes": "...",
 *   "followUpDate":  "2025-06-10"
 * }
 */
public with sharing class MedicineBuilder {

    // ─────────────────────────────────────────────────────────────────────────
    // PUBLIC ENTRY POINT
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Parse the JSON string and upsert Medicine__c + Health_Condition__c
     * records for the given prescription.
     *
     * @param parsedJson     JSON string from EinsteinPromptService
     * @param prescriptionId Salesforce Id of the parent Prescription__c
     */
    public static void buildFromJson(String parsedJson, Id prescriptionId) {
        if (String.isBlank(parsedJson) || prescriptionId == null) {
            logError(prescriptionId, 'buildFromJson called with blank input');
            return;
        }

        ParsedPrescription parsed = deserialise(parsedJson);
        if (parsed == null) return;

        // 1. Back-fill scalar fields on the Prescription record itself
        updatePrescriptionHeader(prescriptionId, parsed);

        // 2. Deactivate previously active medicines for this prescription
        //    (re-parse scenario: patient uploads a corrected file)
        deactivateExistingMedicines(prescriptionId);

        // 3. Insert new Medicine__c records
        List<Medicine__c> medicines = buildMedicineRecords(parsed, prescriptionId);
        if (!medicines.isEmpty()) {
            insert medicines;
        }

        // 4. Create / update Health_Condition__c if diagnosis present
        if (String.isNotBlank(parsed.diagnosis)) {
            Id patientId = getPatientId(prescriptionId);
            HealthConditionBuilder.upsertCondition(
                patientId,
                prescriptionId,
                parsed.diagnosis,
                parsed.icd10Code,
                parsed.prescribingDoctor
            );
        }

        // Enrichment handled by HealthPlanOrchestrator Queueable (avoids too-many-queues)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // DESERIALISATION
    // ─────────────────────────────────────────────────────────────────────────

    private static ParsedPrescription deserialise(String jsonText) {
        // Strip markdown code fences if the LLM wrapped the JSON
        String clean = jsonText.trim()
            .removeStart('```json').removeStart('```')
            .removeEnd('```').trim();
        try {
            return (ParsedPrescription) JSON.deserialize(
                clean, ParsedPrescription.class);
        } catch (JSONException je) {
            // Try untyped fallback and map manually
            return deserialiseUntyped(clean);
        }
    }

    private static ParsedPrescription deserialiseUntyped(String jsonText) {
        try {
            Map<String, Object> root =
                (Map<String, Object>) JSON.deserializeUntyped(jsonText);
            ParsedPrescription p = new ParsedPrescription();
            p.prescribingDoctor = strVal(root, 'prescribingDoctor');
            p.prescriptionDate  = strVal(root, 'prescriptionDate');
            p.diagnosis         = strVal(root, 'diagnosis');
            p.icd10Code         = strVal(root, 'icd10Code');
            p.clinicalNotes     = strVal(root, 'clinicalNotes');
            p.followUpDate      = strVal(root, 'followUpDate');

            Object medsObj = root.get('medicines');
            if (medsObj instanceof List<Object>) {
                p.medicines = new List<MedicineEntry>();
                for (Object m : (List<Object>) medsObj) {
                    Map<String, Object> mMap = (Map<String, Object>) m;
                    MedicineEntry entry = new MedicineEntry();
                    entry.name             = strVal(mMap, 'name');
                    entry.genericName      = strVal(mMap, 'genericName');
                    entry.dosage           = strVal(mMap, 'dosage');
                    entry.frequency        = strVal(mMap, 'frequency');
                    entry.duration         = strVal(mMap, 'duration');
                    entry.instructions     = strVal(mMap, 'instructions');
                    entry.foodRestrictions = strVal(mMap, 'foodRestrictions');
                    entry.sideEffects      = strVal(mMap, 'sideEffects');
                    p.medicines.add(entry);
                }
            }
            return p;
        } catch (Exception e) {
            logError(null, 'Untyped deserialisation failed: ' + e.getMessage());
            return null;
        }
    }

    private static String strVal(Map<String, Object> m, String key) {
        Object v = m.get(key);
        return (v != null) ? String.valueOf(v) : null;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // RECORD BUILDERS
    // ─────────────────────────────────────────────────────────────────────────

    private static List<Medicine__c> buildMedicineRecords(
            ParsedPrescription parsed, Id prescriptionId) {

        List<Medicine__c> records = new List<Medicine__c>();
        if (parsed.medicines == null || parsed.medicines.isEmpty()) return records;

        for (MedicineEntry entry : parsed.medicines) {
            if (String.isBlank(entry.name)) continue;

            Medicine__c med = new Medicine__c(
                Prescription__c        = prescriptionId,
                Medicine_Name__c       = entry.name.abbreviate(200),
                Generic_Name__c        = truncate(entry.genericName, 200),
                Dosage__c              = truncate(entry.dosage, 100),
                Frequency__c           = normaliseFrequency(entry.frequency),
                Duration_Days__c       = parseDurationDays(entry.duration),
                Food_Restrictions__c   = truncate(entry.foodRestrictions, 4000),
                Side_Effects__c        = truncate(entry.sideEffects, 4000),
                Is_Active__c           = true
            );

            // Combine instructions into food restrictions if populated
            if (String.isNotBlank(entry.instructions)) {
                med.Food_Restrictions__c = mergeText(
                    med.Food_Restrictions__c,
                    'Instructions: ' + entry.instructions
                );
            }
            records.add(med);
        }
        return records;
    }

    private static void updatePrescriptionHeader(
            Id prescriptionId, ParsedPrescription parsed) {

        Prescription__c rx = new Prescription__c(Id = prescriptionId);

        if (String.isNotBlank(parsed.prescribingDoctor)) {
            rx.Prescribing_Doctor__c = truncate(parsed.prescribingDoctor, 150);
        }
        if (String.isNotBlank(parsed.prescriptionDate)) {
            try {
                rx.Prescription_Date__c = Date.valueOf(parsed.prescriptionDate);
            } catch (Exception ignored) {}
        }
        if (String.isNotBlank(parsed.clinicalNotes)) {
            rx.Validation_Notes__c = truncate(parsed.clinicalNotes, 32768);
        }
        update rx;

        // Back-fill Medical_Record if one exists for the same patient/date
        backfillMedicalRecord(prescriptionId, parsed);
    }

    private static void backfillMedicalRecord(
            Id prescriptionId, ParsedPrescription parsed) {
        try {
            Prescription__c rx = [
                SELECT Patient__c, Prescription_Date__c
                FROM Prescription__c WHERE Id = :prescriptionId LIMIT 1
            ];
            List<Medical_Record__c> records = [
                SELECT Id FROM Medical_Record__c
                WHERE Patient__c = :rx.Patient__c
                AND Prescription__c = :prescriptionId LIMIT 1
            ];
            if (records.isEmpty()) {
                Medical_Record__c mr = new Medical_Record__c(
                    Patient__c          = rx.Patient__c,
                    Prescription__c     = prescriptionId,
                    Visit_Date__c       = rx.Prescription_Date__c != null ? rx.Prescription_Date__c : Date.today(),
                    Doctor_Name__c      = truncate(parsed.prescribingDoctor, 150),
                    Primary_Diagnosis__c= truncate(parsed.diagnosis, 255),
                    ICD10_Code__c       = truncate(parsed.icd10Code, 20),
                    Clinical_Notes__c   = truncate(parsed.clinicalNotes, 32768),
                    AI_Analysis_Status__c = 'Pending'
                );
                if (String.isNotBlank(parsed.followUpDate)) {
                    try {
                        mr.Followup_Date__c = Date.valueOf(parsed.followUpDate);
                    } catch (Exception ignored) {}
                }
                insert mr;
            }
        } catch (Exception e) {
            logError(prescriptionId, 'backfillMedicalRecord: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    private static void deactivateExistingMedicines(Id prescriptionId) {
        List<Medicine__c> existing = [
            SELECT Id FROM Medicine__c
            WHERE Prescription__c = :prescriptionId AND Is_Active__c = true
        ];
        for (Medicine__c m : existing) { m.Is_Active__c = false; }
        if (!existing.isEmpty()) update existing;
    }

    private static Id getPatientId(Id prescriptionId) {
        return [SELECT Patient__c FROM Prescription__c
                WHERE Id = :prescriptionId LIMIT 1].Patient__c;
    }

    /** Normalise free-text frequency to the Picklist values on Medicine__c */
    private static String normaliseFrequency(String raw) {
        if (String.isBlank(raw)) return null;
        String lower = raw.toLowerCase();
        if (lower.contains('once'))        return 'Once daily';
        if (lower.contains('twice') || lower.contains('bid') || lower.contains('2x'))
                                           return 'Twice daily';
        if (lower.contains('three') || lower.contains('thrice') || lower.contains('tid') || lower.contains('3x'))
                                           return 'Thrice daily';
        if (lower.contains('four') || lower.contains('qid') || lower.contains('4x'))
                                           return 'Four times daily';
        if (lower.contains('week'))        return 'Weekly';
        if (lower.contains('month'))       return 'Monthly';
        if (lower.contains('night') || lower.contains('bedtime') || lower.contains('hs'))
                                           return 'Once daily';
        if (lower.contains('morning'))     return 'Once daily';
        return raw.abbreviate(255); // store as-is if unrecognised
    }

    /** Convert "30 days", "2 weeks", "3 months" → integer days */
    private static Integer parseDurationDays(String raw) {
        if (String.isBlank(raw)) return null;
        String lower = raw.toLowerCase();
        try {
            Pattern p = Pattern.compile('(\\d+)');
            Matcher m = p.matcher(lower);
            if (!m.find()) return null;
            Integer num = Integer.valueOf(m.group(1));
            if (lower.contains('week'))  return num * 7;
            if (lower.contains('month')) return num * 30;
            return num; // assume days
        } catch (Exception e) { return null; }
    }

    private static String truncate(String s, Integer maxLen) {
        if (s == null) return null;
        return s.length() > maxLen ? s.left(maxLen) : s;
    }

    private static String mergeText(String a, String b) {
        if (String.isBlank(a)) return b;
        if (String.isBlank(b)) return a;
        return a + '\n' + b;
    }

    private static Map<Id, String> buildNameMap(List<Medicine__c> meds) {
        Map<Id, String> m = new Map<Id, String>();
        for (Medicine__c med : meds) { m.put(med.Id, med.Medicine_Name__c); }
        return m;
    }

    private static void logError(Id prescriptionId, String msg) {
        System.debug(LoggingLevel.ERROR,
            'MedicineBuilder [' + prescriptionId + ']: ' + msg);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INNER DTO CLASSES  (mirrors the JSON structure from the prompt)
    // ─────────────────────────────────────────────────────────────────────────

    public class ParsedPrescription {
        public String           prescribingDoctor;
        public String           prescriptionDate;
        public String           diagnosis;
        public String           icd10Code;
        public String           clinicalNotes;
        public String           followUpDate;
        public List<MedicineEntry> medicines;
    }

    public class MedicineEntry {
        public String name;
        public String genericName;
        public String dosage;
        public String frequency;
        public String duration;
        public String instructions;
        public String foodRestrictions;
        public String sideEffects;
    }
}