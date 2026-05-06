/**
 * FitnessPlanBuilder
 * Deserialises the JSON response from the Generate_Fitness_Plan prompt
 * and creates/supersedes Fitness_Plan__c records.
 *
 * JSON input shape (from Generate_Fitness_Plan prompt template):
 * {
 *   "planName":                 "Low-Impact Cardiac Rehab Program",
 *   "intensityLevel":           "Low",
 *   "weeklySessions":           4,
 *   "sessionDuration_min":      30,
 *   "medicalClearanceRequired": true,
 *   "exercisesToAvoid":         ["HIIT", "Heavy weightlifting", ...],
 *   "weeklySchedule": {
 *     "monday":    { "focus": "Light Cardio", "exercises": [...] },
 *     "tuesday":   { "focus": "Rest", "exercises": [] },
 *     ...
 *   },
 *   "heartRateZones": { "min": 90, "max": 130, "target": 110 },
 *   "rehabNotes":     "...",
 *   "precautions":    ["...", ...],
 *   "rationale":      "..."
 * }
 *
 * Called by: HealthPlanOrchestrator.generateFitnessPlan()
 */
public with sharing class FitnessPlanBuilder {

    public static void buildFromJson(
            String planJson,
            Id     patientId,
            Id     prescriptionId) {

        if (String.isBlank(planJson) || patientId == null) return;

        ParsedFitnessPlan parsed = deserialise(planJson);
        if (parsed == null) return;

        // Archive previous active fitness plans
        archiveExistingPlans(patientId);

        Integer nextVersion = getNextVersion(patientId);

        Fitness_Plan__c plan = new Fitness_Plan__c(
            Patient__c                    = patientId,
            Plan_Name__c                  = truncate(parsed.planName, 255)
                                            != null ? parsed.planName : 'Fitness Plan v' + nextVersion,
            Status__c                     = 'Active',
            Generated_Date__c             = Date.today(),
            Version__c                    = nextVersion,
            Intensity_Level__c            = normaliseIntensity(parsed.intensityLevel),
            Weekly_Sessions__c            = parsed.weeklySessions,
            Session_Duration_min__c       = parsed.sessionDuration_min,
            Medical_Clearance_Required__c = parsed.medicalClearanceRequired != null ? parsed.medicalClearanceRequired : false,
            Exercises_to_Avoid__c         = listToText(parsed.exercisesToAvoid),
            Weekly_Schedule__c            = parsed.weeklySchedule,
            Heart_Rate_Zones__c           = buildHRZoneText(parsed.heartRateZones),
            Rehab_Notes__c                = truncate(parsed.rehabNotes, 32768),
            AI_Rationale__c               = truncate(parsed.rationale, 32768)
        );

        // Store precautions into AI_Rationale__c addendum (no dedicated field on Fitness plan)
        if (parsed.precautions != null && !parsed.precautions.isEmpty()) {
            String precautionBlock = '\n\n--- PRECAUTIONS ---\n' + listToText(parsed.precautions);
            plan.AI_Rationale__c   = truncate(
                (plan.AI_Rationale__c != null ? plan.AI_Rationale__c : '') + precautionBlock, 32768);
        }

        insert plan;

        HealthHistoryService.logEvent(
            patientId,
            HealthHistoryService.EVT_PLAN_GENERATED,
            'Fitness Plan "' + plan.Plan_Name__c + '" (v' + nextVersion + ') generated'
        );
    }

    // ─────────────────────────────────────────────────────────────────────────

    private static ParsedFitnessPlan deserialise(String jsonText) {
        String clean = jsonText.trim()
            .removeStart('```json').removeStart('```')
            .removeEnd('```').trim();
        return deserialiseUntyped(clean);
    }

    private static ParsedFitnessPlan deserialiseUntyped(String jsonText) {
        try {
            Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(jsonText);
            ParsedFitnessPlan p      = new ParsedFitnessPlan();
            p.planName                 = strVal(root, 'planName');
            p.intensityLevel           = strVal(root, 'intensityLevel');
            p.weeklySessions           = intVal(root, 'weeklySessions');
            p.sessionDuration_min      = intVal(root, 'sessionDuration_min');
            p.medicalClearanceRequired = boolVal(root, 'medicalClearanceRequired');
            p.rehabNotes               = strVal(root, 'rehabNotes');
            p.rationale                = strVal(root, 'rationale');
            p.exercisesToAvoid         = strList(root, 'exercisesToAvoid');
            p.precautions              = strList(root, 'precautions');
            Object wsObj = root.get('weeklySchedule');
            p.weeklySchedule = wsObj != null ? JSON.serialize(wsObj) : null;

            Object hrObj = root.get('heartRateZones');
            if (hrObj instanceof Map<String, Object>) {
                Map<String, Object> hrm = (Map<String, Object>) hrObj;
                p.heartRateZones        = new HeartRateZones();
                p.heartRateZones.min    = intVal(hrm, 'min');
                p.heartRateZones.max    = intVal(hrm, 'max');
                p.heartRateZones.target = intVal(hrm, 'target');
            }
            return p;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'FitnessPlanBuilder deserialise: ' + e.getMessage());
            return null;
        }
    }

    private static void archiveExistingPlans(Id patientId) {
        List<Fitness_Plan__c> active = [
            SELECT Id FROM Fitness_Plan__c
            WHERE Patient__c = :patientId AND Status__c = 'Active'
        ];
        for (Fitness_Plan__c p : active) { p.Status__c = 'Archived'; }
        if (!active.isEmpty()) update active;
    }

    private static Integer getNextVersion(Id patientId) {
        List<AggregateResult> ar = [
            SELECT MAX(Version__c) maxV FROM Fitness_Plan__c WHERE Patient__c = :patientId
        ];
        Object maxV = ar[0].get('maxV');
        return maxV == null ? 1 : Integer.valueOf(maxV) + 1;
    }

    private static String normaliseIntensity(String raw) {
        if (String.isBlank(raw)) return 'Moderate';
        String l = raw.toLowerCase();
        if (l.contains('low'))  return 'Low';
        if (l.contains('high')) return 'High';
        return 'Moderate';
    }

    private static String buildHRZoneText(HeartRateZones hr) {
        if (hr == null) return null;
        return 'Min: ' + (hr.min != null ? hr.min : 0) + ' bpm  |  Target: '
            + (hr.target != null ? hr.target : 0) + ' bpm  |  Max: ' + (hr.max != null ? hr.max : 0) + ' bpm';
    }

    private static String listToText(List<String> items) {
        if (items == null || items.isEmpty()) return null;
        List<String> cleaned = new List<String>();
        for (String s : items) { if (String.isNotBlank(s)) cleaned.add(s.trim()); }
        return String.join(cleaned, '\n');
    }

    private static String  truncate(String s, Integer n)             { return s == null ? null : s.length() > n ? s.left(n) : s; }
    private static String  strVal(Map<String,Object> m, String k)    { Object v = m.get(k); return v != null ? String.valueOf(v) : null; }
    private static Integer intVal(Map<String,Object> m, String k)    { Object v = m.get(k); if (v == null) return null; try { return Integer.valueOf(String.valueOf(v).split('\\.')[0]); } catch(Exception e){ return null; } }
    private static Boolean boolVal(Map<String,Object> m, String k)   { Object v = m.get(k); return v instanceof Boolean ? (Boolean) v : false; }
    private static List<String> strList(Map<String,Object> m, String k) {
        Object v = m.get(k);
        if (!(v instanceof List<Object>)) return new List<String>();
        List<String> r = new List<String>();
        for (Object i : (List<Object>) v) { if (i != null) r.add(String.valueOf(i)); }
        return r;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INNER DTOs
    // ─────────────────────────────────────────────────────────────────────────

    public class ParsedFitnessPlan {
        public String           planName;
        public String           intensityLevel;
        public Integer          weeklySessions;
        public Integer          sessionDuration_min;
        public Boolean          medicalClearanceRequired;
        public List<String>     exercisesToAvoid;
        public String           weeklySchedule;
        public HeartRateZones   heartRateZones;
        public String           rehabNotes;
        public List<String>     precautions;
        public String           rationale;
    }

    public class HeartRateZones {
        public Integer min;
        public Integer max;
        public Integer target;
    }
}