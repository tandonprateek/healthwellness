/**
 * NutritionPlanBuilder
 * Deserialises the JSON response from the Generate_Nutrition_Plan prompt
 * and creates/supersedes Nutrition_Plan__c records.
 *
 * JSON input shape (from Generate_Nutrition_Plan prompt template):
 * {
 *   "planName":       "Diabetic-Friendly Anti-Inflammatory Plan",
 *   "dailyCalories":  1800,
 *   "macros":         { "protein_g": 90, "carbs_g": 200, "fat_g": 60 },
 *   "foodsToAvoid":   ["White rice", "Alcohol", ...],
 *   "recommendedFoods": ["Brown rice", "Spinach", ...],
 *   "weeklyMealPlan": { "monday": { "breakfast": {...}, ... }, ... },
 *   "supplementRecommendations": ["Vitamin D 1000IU", ...],
 *   "precautions":    ["Do not skip meals — risk of hypoglycaemia", ...],
 *   "rationale":      "Given Type 2 Diabetes and Metformin..."
 * }
 *
 * Called by: HealthPlanOrchestrator.generateNutritionPlan()
 */
public with sharing class NutritionPlanBuilder {

    public static void buildFromJson(
            String planJson,
            Id     patientId,
            Id     prescriptionId) {

        if (String.isBlank(planJson) || patientId == null) return;

        ParsedNutritionPlan parsed = deserialise(planJson);
        if (parsed == null) return;

        // Archive all previous active plans for this patient
        archiveExistingPlans(patientId);

        // Calculate next version number
        Integer nextVersion = getNextVersion(patientId);

        // Build the plan record
        Nutrition_Plan__c plan = new Nutrition_Plan__c(
            Patient__c            = patientId,
            Source_Prescription__c = prescriptionId,
            Plan_Name__c          = truncate(parsed.planName, 255)
                                    != null ? parsed.planName : 'Nutrition Plan v' + nextVersion,
            Status__c             = 'Active',
            Generated_Date__c     = Date.today(),
            Version__c            = nextVersion,
            Daily_Calories__c     = parsed.dailyCalories,
            Protein_Target_g__c   = parsed.macros?.protein_g,
            Carb_Target_g__c      = parsed.macros?.carbs_g,
            Fat_Target_g__c       = parsed.macros?.fat_g,
            Foods_to_Avoid__c     = listToText(parsed.foodsToAvoid),
            Recommended_Foods__c  = listToText(parsed.recommendedFoods),
            Weekly_Meal_Plan__c   = buildMealPlanJson(parsed),
            Precautions__c        = listToText(parsed.precautions),
            AI_Rationale__c       = truncate(parsed.rationale, 32768)
        );
        insert plan;

        // Log to health history
        HealthHistoryService.logEvent(
            patientId,
            HealthHistoryService.EVT_PLAN_GENERATED,
            'Nutrition Plan "' + plan.Plan_Name__c + '" (v' + nextVersion + ') generated'
        );
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PRIVATE HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    private static ParsedNutritionPlan deserialise(String jsonText) {
        String clean = jsonText.trim()
            .removeStart('```json').removeStart('```')
            .removeEnd('```').trim();
        return deserialiseUntyped(clean);
    }

    private static ParsedNutritionPlan deserialiseUntyped(String jsonText) {
        try {
            Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(jsonText);
            ParsedNutritionPlan p    = new ParsedNutritionPlan();
            p.planName      = strVal(root, 'planName');
            p.dailyCalories = intVal(root, 'dailyCalories');
            p.rationale     = strVal(root, 'rationale');
            p.foodsToAvoid  = strList(root, 'foodsToAvoid');
            p.recommendedFoods   = strList(root, 'recommendedFoods');
            p.precautions        = strList(root, 'precautions');
            Object wmpObj = root.get('weeklyMealPlan');
            p.weeklyMealPlan = wmpObj != null ? JSON.serialize(wmpObj) : null;

            Object macrosObj = root.get('macros');
            if (macrosObj instanceof Map<String, Object>) {
                Map<String, Object> m = (Map<String, Object>) macrosObj;
                p.macros           = new MacroTargets();
                p.macros.protein_g = decimalVal(m, 'protein_g');
                p.macros.carbs_g   = decimalVal(m, 'carbs_g');
                p.macros.fat_g     = decimalVal(m, 'fat_g');
            }
            return p;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'NutritionPlanBuilder deserialise: ' + e.getMessage());
            return null;
        }
    }

    private static void archiveExistingPlans(Id patientId) {
        List<Nutrition_Plan__c> active = [
            SELECT Id FROM Nutrition_Plan__c
            WHERE Patient__c = :patientId AND Status__c = 'Active'
        ];
        for (Nutrition_Plan__c p : active) { p.Status__c = 'Superseded'; }
        if (!active.isEmpty()) update active;
    }

    private static Integer getNextVersion(Id patientId) {
        List<AggregateResult> ar = [
            SELECT MAX(Version__c) maxV
            FROM Nutrition_Plan__c
            WHERE Patient__c = :patientId
        ];
        Object maxV = ar[0].get('maxV');
        return maxV == null ? 1 : Integer.valueOf(maxV) + 1;
    }

    private static String buildMealPlanJson(ParsedNutritionPlan p) {
        return p.weeklyMealPlan;
    }

    private static String listToText(List<String> items) {
        if (items == null || items.isEmpty()) return null;
        List<String> cleaned = new List<String>();
        for (String s : items) { if (String.isNotBlank(s)) cleaned.add(s.trim()); }
        return String.join(cleaned, '\n');
    }

    private static String truncate(String s, Integer maxLen) {
        if (s == null) return null;
        return s.length() > maxLen ? s.left(maxLen) : s;
    }

    private static String  strVal(Map<String,Object> m, String k)     { Object v = m.get(k); return v != null ? String.valueOf(v) : null; }
    private static Integer intVal(Map<String,Object> m, String k)     { Object v = m.get(k); return v != null ? Integer.valueOf(String.valueOf(v).split('\\.')[0]) : null; }
    private static Decimal decimalVal(Map<String,Object> m, String k) { Object v = m.get(k); return v != null ? Decimal.valueOf(String.valueOf(v)) : null; }

    private static List<String> strList(Map<String,Object> m, String k) {
        Object v = m.get(k);
        if (!(v instanceof List<Object>)) return new List<String>();
        List<String> result = new List<String>();
        for (Object item : (List<Object>) v) { if (item != null) result.add(String.valueOf(item)); }
        return result;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INNER DTOs
    // ─────────────────────────────────────────────────────────────────────────

    public class ParsedNutritionPlan {
        public String        planName;
        public Integer       dailyCalories;
        public MacroTargets  macros;
        public List<String>  foodsToAvoid;
        public List<String>  recommendedFoods;
        public String        weeklyMealPlan;
        public List<String>  supplementRecommendations;
        public List<String>  precautions;
        public String        rationale;
    }

    public class MacroTargets {
        public Decimal protein_g;
        public Decimal carbs_g;
        public Decimal fat_g;
    }
}