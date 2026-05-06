/**
 * SymptomCheckController
 * Apex controller for the symptomChecker LWC.
 *
 * FIX: "You have uncommitted work pending" error.
 *
 * Root cause: The previous version did INSERT (DML) before the Einstein
 * callout. Salesforce does not allow HTTP callouts after uncommitted DML
 * in the same transaction.
 *
 * Solution: CALLOUT FIRST → parse the result → DML last.
 * No DML happens before the HTTP callout in any code path.
 */
public with sharing class SymptomCheckController {

    // ── Public return DTO ────────────────────────────────────────────────────

    public class SymptomResult {
        @AuraEnabled public String  symptomCheckId;
        @AuraEnabled public String  rawJson;
        @AuraEnabled public String  severityLevel;
        @AuraEnabled public String  recommendedAction;
        @AuraEnabled public String  assessment;
        @AuraEnabled public Boolean isMedicationSideEffect;
        @AuraEnabled public String  relatedMedicationName;
        @AuraEnabled public String  redFlags;
        @AuraEnabled public Boolean doctorNotified;
        @AuraEnabled public Boolean success;
        @AuraEnabled public String  errorMessage;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PRIMARY METHOD — called by symptomChecker LWC
    // Order: validate → gather context → CALLOUT → parse → DML → return
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static SymptomResult analyseSymptoms(
            Id     patientId,
            String symptoms,
            String duration) {

        SymptomResult result = new SymptomResult();
        result.success = false;

        // ── 1. Validate inputs (no DML yet) ──────────────────────────────────
        /*if (patientId == null) {
            result.errorMessage = 'Patient ID is required.';
            return result;
        }*/
        if (String.isBlank(symptoms)) {
            result.errorMessage = 'Please describe your symptoms.';
            return result;
        }

        // ── 2. Check AI consent (query only — no DML) ────────────────────────
        List<Patient_Profile__c> profiles = [
            SELECT AI_Consent__c, First_Name__c
            FROM Patient_Profile__c
            WHERE Id = :patientId LIMIT 1
        ];
        if (profiles.isEmpty()) {
            result.errorMessage = 'Patient profile not found.';
            return result;
        }
        if (!profiles[0].AI_Consent__c) {
            result.errorMessage =
                'AI processing consent is required. '
                + 'Please update your profile settings.';
            return result;
        }

        // ── 3. Gather medication context (query only — no DML) ───────────────
        List<Medicine__c> meds = [
            SELECT Medicine_Name__c, Dosage__c, Frequency__c,
                   Side_Effects__c, Food_Restrictions__c
            FROM Medicine__c
            WHERE Prescription__r.Patient__c = :patientId
            AND   Is_Active__c               = true
            ORDER BY Medicine_Name__c ASC
        ];
        String medContext = buildMedContext(meds);

        // ── 4. HTTP CALLOUT to Einstein (no DML before this point) ───────────
        String aiResponse;
        try {
            aiResponse = EinsteinPromptService.callPromptTemplatePublicAI(
                'Analyze_Symptoms',
                new Map<String, String>{
                    'symptoms'    => symptoms,
                    'duration'    => String.isNotBlank(duration)
                                     ? duration : 'Not specified',
                    'medications' => medContext
                }
            );
        } catch (Exception e) {
            result.errorMessage = 'AI analysis failed: ' + e.getMessage();
            return result;
        }

        // ── 5. Parse the AI JSON response (no DML) ───────────────────────────
        ParsedAssessment parsed = parseAIResponse(aiResponse);

        // ── 6. DML — create Symptom_Check__c record ──────────────────────────
        //    This is the ONLY DML and it happens AFTER the callout.
        Symptom_Check__c sc = new Symptom_Check__c(
            Patient__c            = patientId,
            Reported_Symptoms__c  = symptoms,
            Symptom_Duration__c   = duration,
            Check_Date__c         = DateTime.now(),
            AI_Assessment__c      = parsed.assessment != null
                                    ? parsed.assessment.left(32768) : null,
            Severity_Level__c     = parsed.severityLevel,
            Recommended_Action__c = parsed.recommendedAction,
            Red_Flags__c          = parsed.redFlags != null
                                    ? parsed.redFlags.left(4000) : null,
            May_Be_Side_Effect__c = parsed.isMedicationSideEffect,
            Doctor_Notified__c    = (parsed.severityLevel == 'Emergency'
                                    || parsed.severityLevel == 'Severe')
        );
        insert sc;

        // ── 7. Log to health history (separate DML — after callout is done) ──
        try {
            HealthHistoryService.logEvent(
                patientId,
                HealthHistoryService.EVT_SYMPTOM_CHECK,
                'Symptom check completed — Severity: '
                + parsed.severityLevel
                + ' — ' + symptoms.left(200)
            );
        } catch (Exception e) {
            // Non-critical — do not fail the whole request for history log
            System.debug(LoggingLevel.WARN,
                'History log failed (non-critical): ' + e.getMessage());
        }

        // ── 8. Build and return the result ───────────────────────────────────
        result.symptomCheckId         = sc.Id;
        result.rawJson                = aiResponse;
        result.severityLevel          = parsed.severityLevel;
        result.recommendedAction      = parsed.recommendedAction;
        result.assessment             = parsed.assessment;
        result.isMedicationSideEffect = parsed.isMedicationSideEffect;
        result.relatedMedicationName  = parsed.relatedMedicationName;
        result.redFlags               = parsed.redFlags;
        result.doctorNotified         = sc.Doctor_Notified__c;
        result.success                = true;
        return result;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // SAVE method — called when patient clicks "Save to History" in the LWC
    // This is a separate method so it never conflicts with the callout
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static void saveSymptomCheck(
            Id     patientId,
            String symptoms,
            String duration,
            String aiAssessment,
            String severity) {

        // This method only does DML — no callouts — so it is always safe
        try {
            HealthHistoryService.logEvent(
                patientId,
                HealthHistoryService.EVT_SYMPTOM_CHECK,
                'Symptom check saved — Severity: ' + severity
                + ' — Symptoms: ' + (symptoms != null
                                     ? symptoms.left(255) : '')
            );
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN,
                'saveSymptomCheck log error: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PRIVATE HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Build a concise medication summary string for the prompt.
     * Keeps the prompt input short to stay within token limits.
     */
    /**
     * Build a concise medication summary for the AI prompt.
     * Keeps each medicine entry small to avoid token limit errors.
     * Max 10 medications, each entry capped to prevent INTERNAL_ERROR
     * from Einstein when the payload exceeds the model context window.
     */
    private static String buildMedContext(List<Medicine__c> meds) {
        if (meds == null || meds.isEmpty()) {
            return 'No active medications.';
        }
        // Cap at 10 medications to control token usage
        Integer maxMeds = Math.min(meds.size(), 10);
        List<Map<String, String>> medList = new List<Map<String, String>>();
        for (Integer i = 0; i < maxMeds; i++) {
            Medicine__c m = meds[i];
            medList.add(new Map<String, String>{
                'name'         => m.Medicine_Name__c != null
                                  ? m.Medicine_Name__c.left(100) : '',
                'dosage'       => m.Dosage__c != null
                                  ? m.Dosage__c.left(50) : '',
                'frequency'    => m.Frequency__c != null
                                  ? m.Frequency__c.left(50) : '',
                'sideEffects'  => m.Side_Effects__c != null
                                  ? m.Side_Effects__c.left(200) : ''
            });
        }
        // Serialize and hard cap the total payload at 3000 chars
        String result = JSON.serialize(medList);
        return result.length() > 3000 ? result.left(3000) + ']' : result;
    }

    /**
     * Parse the AI JSON response into a typed object.
     * Handles markdown fences, partial JSON, and fallback gracefully.
     */
    private static ParsedAssessment parseAIResponse(String raw) {
        ParsedAssessment p = new ParsedAssessment();
        p.severityLevel          = 'Moderate';
        p.recommendedAction      = 'See Doctor';
        p.isMedicationSideEffect = false;

        if (String.isBlank(raw)) {
            p.assessment = 'Analysis returned no content.';
            return p;
        }

        // Strip markdown code fences if the LLM wrapped the JSON
        String clean = raw.trim()
            .removeStart('```json')
            .removeStart('```')
            .removeEnd('```')
            .trim();

        try {
            Map<String,Object> parsed =
                (Map<String,Object>) JSON.deserializeUntyped(clean);

            p.severityLevel = strVal(parsed, 'severityLevel') != null
                ? normaliseSeverity(strVal(parsed, 'severityLevel'))
                : 'Moderate';

            p.assessment             = strVal(parsed, 'assessment');
            p.recommendedAction      = normaliseAction(
                                           strVal(parsed, 'recommendedAction'));
            p.isMedicationSideEffect = boolVal(parsed, 'isMedicationSideEffect');
            p.relatedMedicationName  = strVal(parsed, 'relatedMedicationName');

            // Red flags — can be array or string
            Object flagsObj = parsed.get('redFlags');
            if (flagsObj instanceof List<Object>) {
                List<String> lines = new List<String>();
                for (Object f : (List<Object>) flagsObj) {
                    if (f != null) lines.add(String.valueOf(f));
                }
                p.redFlags = String.join(lines, '\n');
            } else if (flagsObj instanceof String) {
                p.redFlags = (String) flagsObj;
            }

            // Self-care advice — append to assessment for display
            Object careObj = parsed.get('selfCareAdvice');
            if (careObj instanceof List<Object>) {
                List<String> careLines = new List<String>();
                for (Object c : (List<Object>) careObj) {
                    if (c != null) careLines.add('• ' + String.valueOf(c));
                }
                if (!careLines.isEmpty()) {
                    p.assessment = (p.assessment != null ? p.assessment + '\n\n' : '')
                        + 'Self-care advice:\n'
                        + String.join(careLines, '\n');
                }
            }

        } catch (Exception e) {
            // JSON parse failed — store raw text as assessment
            System.debug(LoggingLevel.WARN,
                'AI JSON parse failed: ' + e.getMessage()
                + ' | raw: ' + raw.left(300));
            p.assessment = clean.left(32768);
        }

        return p;
    }

    private static String normaliseSeverity(String raw) {
        if (String.isBlank(raw)) return 'Moderate';
        String l = raw.toLowerCase().trim();
        if (l.contains('emergency')) return 'Emergency';
        if (l.contains('severe'))    return 'Severe';
        if (l.contains('moderate'))  return 'Moderate';
        if (l.contains('mild'))      return 'Mild';
        return 'Moderate';
    }

    private static String normaliseAction(String raw) {
        if (String.isBlank(raw)) return 'See Doctor';
        String l = raw.toLowerCase().trim();
        if (l.contains('er') || l.contains('emergency')
                || l.contains('immediately') || l.contains('911')) {
            return 'ER Immediately';
        }
        if (l.contains('monitor') || l.contains('watch')) return 'Monitor';
        return 'See Doctor';
    }

    private static String strVal(Map<String,Object> m, String key) {
        Object v = m.get(key);
        return (v != null && !(v instanceof Boolean)) ? String.valueOf(v) : null;
    }

    private static Boolean boolVal(Map<String,Object> m, String key) {
        Object v = m.get(key);
        return (v instanceof Boolean) ? (Boolean) v : false;
    }

    // ── Inner DTO ────────────────────────────────────────────────────────────

    private class ParsedAssessment {
        String  severityLevel;
        String  assessment;
        String  recommendedAction;
        Boolean isMedicationSideEffect;
        String  relatedMedicationName;
        String  redFlags;
    }
}