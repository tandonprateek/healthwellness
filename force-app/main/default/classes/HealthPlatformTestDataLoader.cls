/**
 * HealthPlatformTestDataLoader.apex
 * ─────────────────────────────────────────────────────────────────────────────
 * Execute this script in Developer Console → Debug → Open Execute Anonymous Window
 * OR via Salesforce CLI:  sf apex run --file HealthPlatformTestDataLoader.apex
 *
 * Creates 3 complete patient profiles with all related records:
 *   Patient 1 — Sarah Johnson   (Type 2 Diabetes, Vegetarian, overweight)
 *   Patient 2 — James Martinez  (Hypertension + High Cholesterol, Active)
 *   Patient 3 — Priya Sharma    (Hypothyroidism, recently diagnosed)
 *
 * Each patient gets:
 *   • Patient_Profile__c record
 *   • Prescription__c record (pre-parsed, so plans generate immediately)
 *   • Medicine__c records (2-3 per patient)
 *   • Health_Condition__c records (1-2 per patient)
 *   • Medical_Record__c record
 *   • Nutrition_Plan__c (AI plan stub — ready for agent testing)
 *   • Fitness_Plan__c   (AI plan stub — ready for agent testing)
 *   • Symptom_Check__c  (1 past check per patient)
 *   • Health_History__c (3-4 history events per patient)
 * ─────────────────────────────────────────────────────────────────────────────
 */


// ─── STEP 1: DELETE EXISTING TEST DATA (clean slate) ─────────────────────────
try {
    delete [SELECT Id FROM Health_History__c    WHERE Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Symptom_Check__c     WHERE Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Fitness_Plan__c      WHERE Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Nutrition_Plan__c    WHERE Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Health_Condition__c  WHERE Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Medicine__c          WHERE Prescription__r.Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Medical_Record__c    WHERE Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Prescription__c      WHERE Patient__r.Last_Name__c IN ('Johnson','Martinez','Sharma')];
    delete [SELECT Id FROM Patient_Profile__c   WHERE Last_Name__c IN ('Johnson','Martinez','Sharma')];
} catch(Exception e) {
    System.debug('Cleanup note: ' + e.getMessage());
}

// ─── STEP 2: CREATE PATIENT PROFILES ─────────────────────────────────────────

// Patient 1 — Sarah Johnson: Type 2 Diabetic, Vegetarian, 45 yrs
Patient_Profile__c p1 = new Patient_Profile__c(
    First_Name__c         = 'Sarah',
    Last_Name__c          = 'Johnson',
    Date_of_Birth__c      = Date.newInstance(1979, 3, 15),
    Gender__c             = 'Female',
    Height_cm__c          = 163,
    Weight_kg__c          = 78,
    Blood_Type__c         = 'B+',
    Allergies__c          = 'Penicillin, Shellfish',
    Dietary_Preferences__c= 'Vegetarian',
    Activity_Level__c     = 'Light',
    Fitness_Goal__c       = 'Weight Loss',
    Emergency_Contact__c  = 'Michael Johnson — +1-604-555-0191',
    AI_Consent__c         = true,
    Status__c             = 'Active'
);

// Patient 2 — James Martinez: Hypertension + Cholesterol, Active, 52 yrs
Patient_Profile__c p2 = new Patient_Profile__c(
    First_Name__c         = 'James',
    Last_Name__c          = 'Martinez',
    Date_of_Birth__c      = Date.newInstance(1972, 8, 22),
    Gender__c             = 'Male',
    Height_cm__c          = 178,
    Weight_kg__c          = 88,
    Blood_Type__c         = 'A+',
    Allergies__c          = 'Sulfa drugs',
    Dietary_Preferences__c= 'Low Sodium',
    Activity_Level__c     = 'Moderate',
    Fitness_Goal__c       = 'Maintenance',
    Emergency_Contact__c  = 'Rosa Martinez — +1-604-555-0248',
    AI_Consent__c         = true,
    Status__c             = 'Active'
);

// Patient 3 — Priya Sharma: Hypothyroidism, newly diagnosed, 34 yrs
Patient_Profile__c p3 = new Patient_Profile__c(
    First_Name__c         = 'Priya',
    Last_Name__c          = 'Sharma',
    Date_of_Birth__c      = Date.newInstance(1990, 11, 7),
    Gender__c             = 'Female',
    Height_cm__c          = 158,
    Weight_kg__c          = 62,
    Blood_Type__c         = 'O+',
    Allergies__c          = 'Latex, NSAIDs',
    Dietary_Preferences__c= 'Gluten-Free',
    Activity_Level__c     = 'Moderate',
    Fitness_Goal__c       = 'Maintenance',
    Emergency_Contact__c  = 'Raj Sharma — +1-604-555-0317',
    AI_Consent__c         = true,
    Status__c             = 'Active'
);

insert new List<Patient_Profile__c>{ p1, p2, p3 };
// System.debug('✅ Patients created: ' + p1.Id + ' | ' + p2.Id + ' | ' + p3.Id);

// ─── STEP 3: CREATE PRESCRIPTIONS ────────────────────────────────────────────

Prescription__c rx1 = new Prescription__c(
    Patient__c             = p1.Id,
    File_Name__c           = 'sarah_johnson_prescription_march2025.pdf',
    File_Type__c           = 'PDF',
    Parse_Status__c        = 'Parsed',
    Content_Document_Id__c = 'TESTDOC001',
    Upload_Date__c         = DateTime.now().addDays(-14),
    Prescribing_Doctor__c  = 'Dr. Amanda Clarke',
    Prescription_Date__c   = Date.today().addDays(-14),
    Extracted_Text__c      = 'Dr. Amanda Clarke — General Physician\nPatient: Sarah Johnson\nDiagnosis: Type 2 Diabetes (E11.9)\nRx: Metformin 500mg BID x90d. Avoid alcohol.\nRx: Atorvastatin 10mg QD at bedtime x180d. Avoid grapefruit.\nFollow up: 3 months.',
    Parsed_JSON__c         = '{"prescribingDoctor":"Dr. Amanda Clarke","diagnosis":"Type 2 Diabetes","icd10Code":"E11.9","medicines":[{"name":"Metformin","dosage":"500mg","frequency":"Twice daily","duration":"90 days","foodRestrictions":"Avoid alcohol, high-carb foods","sideEffects":"Nausea, diarrhoea"},{"name":"Atorvastatin","dosage":"10mg","frequency":"Once daily","duration":"180 days","foodRestrictions":"Avoid grapefruit juice","sideEffects":"Muscle pain, liver enzyme elevation"}]}'
);

Prescription__c rx2 = new Prescription__c(
    Patient__c             = p2.Id,
    File_Name__c           = 'james_martinez_prescription_feb2025.xlsx',
    File_Type__c           = 'Excel',
    Parse_Status__c        = 'Parsed',
    Content_Document_Id__c = 'TESTDOC002',
    Upload_Date__c         = DateTime.now().addDays(-30),
    Prescribing_Doctor__c  = 'Dr. Kevin Okafor',
    Prescription_Date__c   = Date.today().addDays(-30),
    Extracted_Text__c      = 'Dr. Kevin Okafor — Cardiologist\nDiagnosis: Essential Hypertension (I10), Hyperlipidaemia (E78.5)\nRx: Lisinopril 10mg OD. Avoid salt substitutes with potassium.\nRx: Amlodipine 5mg OD. Monitor ankle swelling.\nRx: Rosuvastatin 20mg OD at bedtime. Avoid high-fat meals.',
    Parsed_JSON__c         = '{"prescribingDoctor":"Dr. Kevin Okafor","diagnosis":"Essential Hypertension","icd10Code":"I10","medicines":[{"name":"Lisinopril","dosage":"10mg","frequency":"Once daily","foodRestrictions":"Avoid potassium salt substitutes, excessive potassium foods","sideEffects":"Dry cough, dizziness"},{"name":"Amlodipine","dosage":"5mg","frequency":"Once daily","foodRestrictions":"No major restrictions","sideEffects":"Ankle swelling, flushing"},{"name":"Rosuvastatin","dosage":"20mg","frequency":"Once daily","foodRestrictions":"Avoid high-fat meals","sideEffects":"Muscle aches, headache"}]}'
);

Prescription__c rx3 = new Prescription__c(
    Patient__c             = p3.Id,
    File_Name__c           = 'priya_sharma_prescription_april2025.pdf',
    File_Type__c           = 'PDF',
    Parse_Status__c        = 'Parsed',
    Content_Document_Id__c = 'TESTDOC003',
    Upload_Date__c         = DateTime.now().addDays(-7),
    Prescribing_Doctor__c  = 'Dr. Sunita Rao',
    Prescription_Date__c   = Date.today().addDays(-7),
    Extracted_Text__c      = 'Dr. Sunita Rao — Endocrinologist\nDiagnosis: Hypothyroidism (E03.9)\nRx: Levothyroxine 50mcg OD on empty stomach. Take 30-60 min before breakfast. Avoid calcium/iron supplements within 4 hours.',
    Parsed_JSON__c         = '{"prescribingDoctor":"Dr. Sunita Rao","diagnosis":"Hypothyroidism","icd10Code":"E03.9","medicines":[{"name":"Levothyroxine","dosage":"50mcg","frequency":"Once daily","instructions":"Take 30-60 minutes before breakfast on empty stomach","foodRestrictions":"Avoid calcium supplements, iron, soy, high-fibre foods within 4 hours of dose","sideEffects":"Palpitations if overdosed, hair loss initially"}]}'
);

insert new List<Prescription__c>{ rx1, rx2, rx3 };
// System.debug('✅ Prescriptions created.');

// ─── STEP 4: CREATE MEDICINES ─────────────────────────────────────────────────

List<Medicine__c> allMeds = new List<Medicine__c>{
    // Sarah — Metformin
    new Medicine__c(
        Prescription__c       = rx1.Id,
        Medicine_Name__c      = 'Metformin',
        Generic_Name__c       = 'Metformin Hydrochloride',
        Dosage__c             = '500mg',
        Frequency__c          = 'Twice daily',
        Duration_Days__c      = 90,
        Is_Active__c          = true,
        Food_Restrictions__c  = 'Avoid alcohol — increases risk of lactic acidosis. Avoid excessive carbohydrates and sugary foods. Do not skip meals.',
        Exercise_Restrictions__c = 'No major restrictions. Moderate exercise recommended and beneficial for blood sugar control.',
        Side_Effects__c       = 'Nausea (common at start — take with food), diarrhoea, stomach upset, metallic taste. Rare: vitamin B12 deficiency with long-term use.',
        Drug_Interactions__c  = 'Contrast dye (hold 48h before CT scan), excessive alcohol.',
        AI_Nutrition_Impact__c = 'Metformin reduces vitamin B12 absorption over time. Ensure adequate B12 from eggs, dairy, or fortified foods. Eating with food significantly reduces GI side effects. Low glycaemic diet enhances medication efficacy.'
    ),
    // Sarah — Atorvastatin
    new Medicine__c(
        Prescription__c       = rx1.Id,
        Medicine_Name__c      = 'Atorvastatin',
        Generic_Name__c       = 'Atorvastatin Calcium',
        Dosage__c             = '10mg',
        Frequency__c          = 'Once daily',
        Duration_Days__c      = 180,
        Is_Active__c          = true,
        Food_Restrictions__c  = 'AVOID grapefruit and grapefruit juice — significantly increases drug levels. Limit high-fat meals.',
        Exercise_Restrictions__c = 'Report unexplained muscle pain or weakness immediately (rare myopathy). Otherwise regular exercise is encouraged.',
        Side_Effects__c       = 'Muscle pain (myalgia), liver enzyme elevation, headache, digestive problems. Rare: rhabdomyolysis (severe muscle breakdown).',
        Drug_Interactions__c  = 'Grapefruit juice, certain antibiotics (clarithromycin), antifungals.',
        AI_Nutrition_Impact__c = 'Grapefruit compounds (furanocoumarins) inhibit the enzyme that breaks down Atorvastatin, potentially causing toxicity. Avoid ALL grapefruit products. CoQ10 levels may be reduced — consider foods rich in CoQ10 (beef, fish, nuts).'
    ),
    // James — Lisinopril
    new Medicine__c(
        Prescription__c       = rx2.Id,
        Medicine_Name__c      = 'Lisinopril',
        Generic_Name__c       = 'Lisinopril',
        Dosage__c             = '10mg',
        Frequency__c          = 'Once daily',
        Duration_Days__c      = 365,
        Is_Active__c          = true,
        Food_Restrictions__c  = 'Avoid potassium-based salt substitutes (e.g., Lo-Salt). Limit high-potassium foods if blood potassium is elevated (bananas, oranges, potatoes in excess). Avoid NSAIDs.',
        Exercise_Restrictions__c = 'Avoid rapid position changes (can cause dizziness). Stay hydrated — dehydration worsens blood pressure drops.',
        Side_Effects__c       = 'Persistent dry cough (very common — may require medication change), dizziness (especially on standing), elevated potassium, rare but serious angioedema (facial swelling).',
        Drug_Interactions__c  = 'NSAIDs reduce effectiveness. Potassium supplements dangerous. Diuretics increase hypotension risk.',
        AI_Nutrition_Impact__c = 'Low-sodium diet (<2g/day) is critical to enhance Lisinopril effectiveness. Mediterranean-style diet recommended. Avoid processed foods, canned soups, and fast food due to hidden sodium.'
    ),
    // James — Amlodipine
    new Medicine__c(
        Prescription__c       = rx2.Id,
        Medicine_Name__c      = 'Amlodipine',
        Generic_Name__c       = 'Amlodipine Besylate',
        Dosage__c             = '5mg',
        Frequency__c          = 'Once daily',
        Duration_Days__c      = 365,
        Is_Active__c          = true,
        Food_Restrictions__c  = 'No major dietary restrictions. Regular meals preferred. Small amounts of grapefruit are generally okay (unlike Atorvastatin), but consistency is best.',
        Exercise_Restrictions__c = 'Monitor for ankle swelling during exercise. Elevate legs after prolonged standing. Avoid very hot environments (hot tubs, saunas) as can worsen low blood pressure.',
        Side_Effects__c       = 'Ankle/leg swelling (peripheral oedema — very common), flushing, headache, dizziness, palpitations.',
        Drug_Interactions__c  = 'Other BP medications (additive effect). Some antifungals.',
        AI_Nutrition_Impact__c = 'Reduce sodium intake to manage ankle swelling. Magnesium-rich foods (leafy greens, nuts) may complement calcium channel blocker therapy.'
    ),
    // James — Rosuvastatin
    new Medicine__c(
        Prescription__c       = rx2.Id,
        Medicine_Name__c      = 'Rosuvastatin',
        Generic_Name__c       = 'Rosuvastatin Calcium',
        Dosage__c             = '20mg',
        Frequency__c          = 'Once daily',
        Duration_Days__c      = 365,
        Is_Active__c          = true,
        Food_Restrictions__c  = 'Avoid large amounts of alcohol. Take at bedtime on empty stomach or with small meal. Avoid antacid medications within 2 hours.',
        Exercise_Restrictions__c = 'Report any unexplained muscle pain or weakness. Asian patients and those over 65 are at higher risk of muscle side effects — reduce intensity if muscle symptoms occur.',
        Side_Effects__c       = 'Muscle aches, headache, abdominal pain, nausea, constipation. Rare: myopathy, rhabdomyolysis.',
        Drug_Interactions__c  = 'Warfarin (increases bleeding risk), certain HIV medications, gemfibrozil.',
        AI_Nutrition_Impact__c = 'Heart-healthy diet (DASH or Mediterranean) enhances Rosuvastatin effectiveness. Omega-3 fatty acids from fish, walnuts, and flaxseed are synergistic. Limit saturated fat.'
    ),
    // Priya — Levothyroxine
    new Medicine__c(
        Prescription__c       = rx3.Id,
        Medicine_Name__c      = 'Levothyroxine',
        Generic_Name__c       = 'Levothyroxine Sodium',
        Dosage__c             = '50mcg',
        Frequency__c          = 'Once daily',
        Duration_Days__c      = 365,
        Is_Active__c          = true,
        Food_Restrictions__c  = 'CRITICAL: Take 30-60 minutes BEFORE breakfast on empty stomach with water only. The following interfere if taken within 4 hours: Calcium supplements, Iron supplements, Antacids (calcium-based), Soy products, High-fibre foods in large quantities, Coffee.',
        Exercise_Restrictions__c = 'No restrictions once dose is stabilised. Intense exercise before dose stabilisation may cause palpitations — monitor heart rate.',
        Side_Effects__c       = 'When properly dosed: minimal. Overdose signs: palpitations, anxiety, weight loss, tremors, heat intolerance, sweating. Underdose signs: fatigue, weight gain, cold intolerance, constipation.',
        Drug_Interactions__c  = 'Calcium carbonate (antacids), ferrous sulphate (iron), cholestyramine. Many drugs interfere — review all medications with doctor.',
        AI_Nutrition_Impact__c = 'TIMING IS CRITICAL. Consistency in when you take Levothyroxine relative to food is essential. Selenium-rich foods (Brazil nuts, tuna, eggs) support thyroid function. Avoid excessive raw cruciferous vegetables (kale, Brussels sprouts) — cooking reduces goitrogenic effects. Adequate iodine from iodised salt or seaweed (in moderation).'
    )
};
insert allMeds;
// System.debug('✅ Medicines created: ' + allMeds.size() + ' records.');

// ─── STEP 5: CREATE HEALTH CONDITIONS ─────────────────────────────────────────

List<Health_Condition__c> allConditions = new List<Health_Condition__c>{
    // Sarah
    new Health_Condition__c(
        Patient__c        = p1.Id,
        Condition_Name__c = 'Type 2 Diabetes Mellitus',
        ICD10_Code__c     = 'E11.9',
        Severity__c       = 'Moderate',
        Status__c         = 'Active',
        Is_Chronic__c     = true,
        Onset_Date__c     = Date.today().addDays(-180),
        Diagnosed_By__c   = 'Dr. Amanda Clarke',
        Requires_Monitoring__c = true,
        Condition_Notes__c = 'HbA1c: 7.8% at diagnosis. Target: below 7.0%. Blood sugar monitoring twice daily recommended.',
        AI_Diet_Impact__c  = 'Low glycaemic index diet essential. Target carb intake 45-60g per meal. Consistent meal timing critical for blood sugar control. Avoid sugary beverages entirely.',
        AI_Exercise_Impact__c = 'Post-meal walking (15-20 min) significantly improves blood sugar. Moderate aerobic exercise 150 min/week recommended. Resistance training 2x/week improves insulin sensitivity.'
    ),
    new Health_Condition__c(
        Patient__c        = p1.Id,
        Condition_Name__c = 'Hyperlipidaemia',
        ICD10_Code__c     = 'E78.5',
        Severity__c       = 'Mild',
        Status__c         = 'Active',
        Is_Chronic__c     = true,
        Onset_Date__c     = Date.today().addDays(-180),
        Diagnosed_By__c   = 'Dr. Amanda Clarke',
        Requires_Monitoring__c = true,
        Condition_Notes__c = 'LDL: 3.8 mmol/L. HDL: 1.1 mmol/L. Total cholesterol: 5.9 mmol/L. Target LDL < 2.6 mmol/L.'
    ),
    // James
    new Health_Condition__c(
        Patient__c        = p2.Id,
        Condition_Name__c = 'Essential Hypertension',
        ICD10_Code__c     = 'I10',
        Severity__c       = 'Moderate',
        Status__c         = 'Active',
        Is_Chronic__c     = true,
        Onset_Date__c     = Date.today().addDays(-365),
        Diagnosed_By__c   = 'Dr. Kevin Okafor',
        Requires_Monitoring__c = true,
        Condition_Notes__c = 'BP at diagnosis: 158/96 mmHg. Target: below 130/80. Daily home monitoring recommended. Reduce sodium to <2g/day.',
        AI_Diet_Impact__c  = 'DASH diet highly recommended. Reduce sodium, increase potassium (unless on Lisinopril), magnesium, calcium. Limit alcohol to <1 drink/day. Avoid caffeine spikes.',
        AI_Exercise_Impact__c = 'Aerobic exercise 150 min/week lowers BP by 5-8 mmHg. Avoid isometric exercises (heavy lifting, planks > 30s). No Valsalva manoeuvre. Monitor BP before and after exercise.'
    ),
    new Health_Condition__c(
        Patient__c        = p2.Id,
        Condition_Name__c = 'Hyperlipidaemia',
        ICD10_Code__c     = 'E78.5',
        Severity__c       = 'Moderate',
        Status__c         = 'Active',
        Is_Chronic__c     = true,
        Onset_Date__c     = Date.today().addDays(-365),
        Diagnosed_By__c   = 'Dr. Kevin Okafor',
        Condition_Notes__c = 'LDL: 4.2 mmol/L. On Rosuvastatin 20mg. Recheck in 3 months.'
    ),
    // Priya
    new Health_Condition__c(
        Patient__c        = p3.Id,
        Condition_Name__c = 'Hypothyroidism',
        ICD10_Code__c     = 'E03.9',
        Severity__c       = 'Mild',
        Status__c         = 'Active',
        Is_Chronic__c     = true,
        Onset_Date__c     = Date.today().addDays(-30),
        Diagnosed_By__c   = 'Dr. Sunita Rao',
        Requires_Monitoring__c = true,
        Condition_Notes__c = 'TSH: 8.4 mIU/L (normal: 0.4-4.0). Free T4: low. Starting Levothyroxine 50mcg. Recheck TSH in 6-8 weeks.',
        AI_Diet_Impact__c  = 'Selenium-rich foods support thyroid function (Brazil nuts, tuna, sardines). Adequate iodine important. Limit raw cruciferous vegetables — cooking neutralises goitrogens. Avoid excessive soy. Consistent meal timing critical due to Levothyroxine timing requirements.',
        AI_Exercise_Impact__c = 'Energy levels may be low initially while dose is being optimised. Start with low-intensity walking, yoga, swimming. Increase intensity as TSH normalises (typically 6-8 weeks). Avoid overexertion which can stress an under-treated thyroid.'
    )
};
insert allConditions;
// System.debug('✅ Health Conditions created: ' + allConditions.size() + ' records.');

// ─── STEP 6: CREATE MEDICAL RECORDS ──────────────────────────────────────────

List<Medical_Record__c> allRecords = new List<Medical_Record__c>{
    new Medical_Record__c(
        Patient__c           = p1.Id,
        Prescription__c      = rx1.Id,
        Visit_Date__c        = Date.today().addDays(-14),
        Doctor_Name__c       = 'Dr. Amanda Clarke',
        Doctor_Specialization__c = 'General',
        Primary_Diagnosis__c = 'Type 2 Diabetes Mellitus',
        ICD10_Code__c        = 'E11.9',
        Clinical_Notes__c    = 'Patient presents with polyuria, polydipsia, and fatigue for 3 months. FBS 9.8 mmol/L, HbA1c 7.8%. Starting Metformin 500mg BID and Atorvastatin 10mg QD for concurrent hyperlipidaemia. Patient counselled on diabetic diet and exercise.',
        Lab_Results__c       = 'FBS: 9.8 mmol/L (high)\nHbA1c: 7.8% (high)\nTotal Cholesterol: 5.9 mmol/L (high)\nLDL: 3.8 mmol/L (high)\nHDL: 1.1 mmol/L (low)\nCreatinine: 72 umol/L (normal)\nBP: 126/80 mmHg',
        Followup_Date__c     = Date.today().addMonths(3),
        AI_Analysis_Status__c = 'Complete'
    ),
    new Medical_Record__c(
        Patient__c           = p2.Id,
        Prescription__c      = rx2.Id,
        Visit_Date__c        = Date.today().addDays(-30),
        Doctor_Name__c       = 'Dr. Kevin Okafor',
        Doctor_Specialization__c = 'Cardiology',
        Primary_Diagnosis__c = 'Essential Hypertension',
        ICD10_Code__c        = 'I10',
        Clinical_Notes__c    = 'Patient with 12-month history of elevated BP. Lifestyle modifications insufficient. Starting triple therapy: Lisinopril 10mg + Amlodipine 5mg + Rosuvastatin 20mg. 24h BP monitoring scheduled. Emphasised sodium restriction and DASH diet.',
        Lab_Results__c       = 'BP: 158/96 mmHg (high)\nHeart Rate: 76 bpm\nLDL: 4.2 mmol/L (high)\nHDL: 0.9 mmol/L (low)\nTriglycerides: 2.8 mmol/L (high)\nCreatinine: 88 umol/L (normal)\nPotassium: 4.1 mEq/L (normal)',
        Followup_Date__c     = Date.today().addMonths(1),
        AI_Analysis_Status__c = 'Complete'
    ),
    new Medical_Record__c(
        Patient__c           = p3.Id,
        Prescription__c      = rx3.Id,
        Visit_Date__c        = Date.today().addDays(-7),
        Doctor_Name__c       = 'Dr. Sunita Rao',
        Doctor_Specialization__c = 'Cardiology',
        Primary_Diagnosis__c = 'Hypothyroidism',
        ICD10_Code__c        = 'E03.9',
        Clinical_Notes__c    = 'Patient complains of fatigue, weight gain of 5kg over 3 months, cold intolerance, and constipation. TSH elevated at 8.4 mIU/L. Initiating Levothyroxine 50mcg. Patient counselled extensively on timing of medication. Anti-TPO antibodies positive — likely Hashimoto\'s thyroiditis.',
        Lab_Results__c       = 'TSH: 8.4 mIU/L (HIGH — normal: 0.4-4.0)\nFree T4: 10.2 pmol/L (low-normal)\nAnti-TPO: 248 IU/mL (HIGH — suggests Hashimoto\'s)\nFBC: Normal\nIron studies: Normal',
        Followup_Date__c     = Date.today().addDays(45),
        AI_Analysis_Status__c = 'Complete'
    )
};
insert allRecords;
// System.debug('✅ Medical Records created.');

// ─── STEP 7: CREATE NUTRITION PLANS ──────────────────────────────────────────

List<Nutrition_Plan__c> allNutritionPlans = new List<Nutrition_Plan__c>{
    new Nutrition_Plan__c(
        Patient__c             = p1.Id,
        Source_Prescription__c = rx1.Id,
        Plan_Name__c           = 'Diabetic-Friendly Vegetarian Nutrition Plan',
        Status__c              = 'Active',
        Generated_Date__c      = DateTime.now().addDays(-12),
        Version__c             = 1,
        Daily_Calories__c      = 1650,
        Protein_Target_g__c    = 85,
        Carb_Target_g__c       = 185,
        Fat_Target_g__c        = 55,
        Foods_to_Avoid__c      = 'Alcohol (interacts with Metformin — risk of lactic acidosis)\nGrapefruit and grapefruit juice (interacts with Atorvastatin)\nWhite bread, white rice, sugary cereals (high glycaemic)\nSugary drinks, fruit juices, sodas\nSweets, cakes, biscuits, pastries\nDeep fried foods\nProcessed snacks (high sodium + refined carbs)',
        Recommended_Foods__c   = 'Brown rice, quinoa, whole wheat bread (measured portions — 45-60g carbs per meal)\nLeafy greens: spinach, kale, methi (fenugreek) — rich in magnesium\nLegumes: lentils, chickpeas, kidney beans (low GI + protein)\nGreek yogurt (protein + probiotics)\nWalnuts, almonds, pumpkin seeds (healthy fats)\nBerries: strawberries, blueberries (low sugar, high fibre)\nEggs (complete protein, no restrictions)\nOlive oil for cooking',
        Weekly_Meal_Plan__c    = '{"monday":{"breakfast":{"name":"Masala oats with nuts","calories":320,"protein":"12g","carbs":"42g"},"lunch":{"name":"Dal with brown rice and salad","calories":480,"protein":"22g","carbs":"65g"},"dinner":{"name":"Paneer tikka with roti and raita","calories":520,"protein":"28g","carbs":"48g"},"snacks":{"name":"Apple with 10 almonds","calories":180,"protein":"4g","carbs":"22g"}},"tuesday":{"breakfast":{"name":"Greek yogurt parfait with berries","calories":290,"protein":"18g","carbs":"35g"},"lunch":{"name":"Chickpea curry with whole wheat chapati","calories":490,"protein":"20g","carbs":"68g"},"dinner":{"name":"Tofu stir-fry with quinoa","calories":510,"protein":"26g","carbs":"55g"},"snacks":{"name":"Celery with hummus","calories":120,"protein":"5g","carbs":"12g"}}}',
        Precautions__c         = '• [Medication] NEVER eat grapefruit — Atorvastatin interaction causes dangerous drug accumulation\n• [Medication] Take Metformin WITH food, not on empty stomach — prevents severe nausea\n• [Nutrition] Keep carbohydrates CONSISTENT across meals — prevents blood sugar spikes\n• [Condition] Check blood sugar 2 hours after meals during plan adjustment period\n• [Nutrition] Ensure B12-rich foods daily (eggs, dairy) — Metformin depletes B12 long-term',
        AI_Rationale__c        = 'This plan is designed for a 45-year-old vegetarian woman with Type 2 Diabetes and Hyperlipidaemia. Caloric target of 1650 kcal supports gradual weight loss at Sarah\'s current BMI of 29.4. Carbohydrate content (185g/day) follows ADA guidelines for blood glucose management, distributed evenly to prevent spikes. High protein (85g) from vegetarian sources maintains satiety and muscle mass. Low saturated fat supports Atorvastatin therapy. All grapefruit eliminated due to Atorvastatin. Metformin requires consistent carbohydrate intake — skipping meals is contraindicated.'
    ),
    new Nutrition_Plan__c(
        Patient__c             = p2.Id,
        Source_Prescription__c = rx2.Id,
        Plan_Name__c           = 'DASH Diet for Hypertension & Cholesterol Management',
        Status__c              = 'Active',
        Generated_Date__c      = DateTime.now().addDays(-28),
        Version__c             = 1,
        Daily_Calories__c      = 2100,
        Protein_Target_g__c    = 105,
        Carb_Target_g__c       = 262,
        Fat_Target_g__c        = 70,
        Foods_to_Avoid__c      = 'Table salt and salt substitutes with potassium (interacts with Lisinopril)\nProcessed meats (bacon, deli meats, sausage) — extreme sodium\nCanned soups unless low-sodium varieties\nFast food — excessive sodium and saturated fat\nAlcohol (raises blood pressure, interacts with all 3 medications)\nFull-fat dairy (saturated fat worsens cholesterol)\nCoconut oil, palm oil (saturated fats)',
        Recommended_Foods__c   = 'Fatty fish: salmon, mackerel, sardines (3x/week for omega-3 — reduces triglycerides)\nOats and barley (beta-glucan lowers LDL)\nBerries (flavonoids support heart health)\nAvocado (healthy monounsaturated fat)\nOlive oil (replaces saturated fats)\nNuts: walnuts, almonds (omega-3 + plant sterols)\nLegumes: beans, lentils (fibre lowers cholesterol)\nGarlic (small BP-lowering effect)\nLeafy greens (magnesium, potassium, folate)',
        Weekly_Meal_Plan__c    = '{"monday":{"breakfast":{"name":"Steel-cut oatmeal with berries and walnuts","calories":380,"protein":"12g","carbs":"58g"},"lunch":{"name":"Grilled salmon with quinoa and broccoli","calories":520,"protein":"38g","carbs":"52g"},"dinner":{"name":"Chicken breast with roasted vegetables and sweet potato","calories":580,"protein":"42g","carbs":"65g"},"snacks":{"name":"Unsalted almonds and an orange","calories":220,"protein":"7g","carbs":"22g"}}}',
        Precautions__c         = '• [Medication] AVOID all salt substitutes (Lo-Salt, Nu-Salt) — contain potassium, dangerous with Lisinopril\n• [Condition] Sodium target: UNDER 1500mg/day (not 2000mg — James has moderate hypertension)\n• [Medication] Take Rosuvastatin at BEDTIME — liver makes most cholesterol at night\n• [Condition] Monitor ankle swelling — if worsening with sodium, report to Dr. Okafor\n• [Nutrition] Weigh portions — calorie creep is common in men',
        AI_Rationale__c        = 'DASH diet specifically validated for Essential Hypertension. James\'s caloric target of 2100 kcal maintains weight at BMI 27.8. Sodium restriction below 1500mg/day is clinically significant for his level of hypertension. High omega-3 from fatty fish synergises with Rosuvastatin to reduce triglycerides. Potassium-rich foods are normally recommended in DASH, but must be moderate here due to Lisinopril (ACE inhibitor) increasing potassium retention — a key drug-diet interaction specific to James\'s regimen.'
    ),
    new Nutrition_Plan__c(
        Patient__c             = p3.Id,
        Source_Prescription__c = rx3.Id,
        Plan_Name__c           = 'Thyroid-Supportive Gluten-Free Nutrition Plan',
        Status__c              = 'Active',
        Generated_Date__c      = DateTime.now().addDays(-5),
        Version__c             = 1,
        Daily_Calories__c      = 1850,
        Protein_Target_g__c    = 95,
        Carb_Target_g__c       = 220,
        Fat_Target_g__c        = 65,
        Foods_to_Avoid__c      = 'ALL gluten (wheat, barley, rye, spelt) — patient is gluten-free\nWithin 4 hours of Levothyroxine: coffee, calcium-fortified foods, iron-rich meals, antacids, soy milk, soy products\nExcessive raw cruciferous vegetables: raw kale smoothies, large raw cabbage portions (cook these instead)\nExcessive soy: soy milk, tofu in very large amounts (goitrogenic)\nProcessed foods with artificial additives',
        Recommended_Foods__c   = '2-3 Brazil nuts per day (highest food source of selenium — critical for thyroid)\nIodised salt (adequate iodine for thyroid hormone synthesis)\nWild-caught fish (selenium + iodine + omega-3)\nEggs (complete nutrition, selenium)\nGluten-free whole grains: quinoa, brown rice, buckwheat, teff\nColourful vegetables and fruits (antioxidants, anti-inflammatory)\nFermented foods: yogurt, kefir (gut health important in Hashimoto\'s)\nExtra virgin olive oil',
        Precautions__c         = '• [Medication] CRITICAL TIMING: Levothyroxine must be taken on empty stomach 30-60 min before ANY food or drink (except water)\n• [Medication] Coffee, calcium, iron — wait 4 hours after Levothyroxine before consuming these\n• [Condition] Hashimoto\'s is autoimmune — anti-inflammatory diet recommended\n• [Condition] Energy levels will be low for 6-8 weeks while dose stabilises — plan light meals that are easy to prepare\n• [Nutrition] 2-3 Brazil nuts daily provides optimal selenium — do not exceed 5 (selenium toxicity risk)',
        AI_Rationale__c        = 'Priya has newly diagnosed Hypothyroidism with positive Anti-TPO antibodies indicating Hashimoto\'s thyroiditis (autoimmune). Gluten-free requirement is pre-existing. The plan prioritises selenium-rich foods (critical cofactor for converting T4 to active T3 thyroid hormone) and adequate iodine (substrate for thyroid hormone synthesis). Anti-inflammatory focus addresses Hashimoto\'s autoimmune component. Levothyroxine absorption is extremely sensitive to food timing — the plan schedule is built around the medication window. Caloric target of 1850 kcal maintains healthy weight while supporting thyroid hormone function.'
    )
};
insert allNutritionPlans;
// System.debug('✅ Nutrition Plans created.');

// ─── STEP 8: CREATE FITNESS PLANS ─────────────────────────────────────────────

List<Fitness_Plan__c> allFitnessPlans = new List<Fitness_Plan__c>{
    new Fitness_Plan__c(
        Patient__c                    = p1.Id,
        Plan_Name__c                  = 'Diabetic Weight Loss Program — Low Impact',
        Status__c                     = 'Active',
        Generated_Date__c             = DateTime.now().addDays(-12),
        Version__c                    = 1,
        Intensity_Level__c            = 'Low',
        Weekly_Sessions__c            = 5,
        Session_Duration_min__c       = 30,
        Medical_Clearance_Required__c = false,
        Heart_Rate_Zones__c           = 'Min: 95 bpm  |  Target: 110-125 bpm  |  Max: 135 bpm (based on age 45, diabetes present)',
        Exercises_to_Avoid__c         = 'High-intensity interval training (HIIT) — blood sugar too unpredictable\nHeavy weightlifting until blood sugar is stabilised\nExercise while fasting or if blood sugar < 5.5 mmol/L\nHot yoga (dehydration worsens blood sugar control)',
        Weekly_Schedule__c            = '{"monday":{"focus":"Post-dinner walk","exercises":[{"name":"Brisk walking","sets":"1","reps":"20 minutes","rest":"None","intensity":"Low","type":"cardio"}]},"tuesday":{"focus":"Gentle strength","exercises":[{"name":"Bodyweight squats","sets":"3","reps":"12","rest":"60s","intensity":"Low","type":"strength"},{"name":"Wall push-ups","sets":"3","reps":"10","rest":"60s","intensity":"Low","type":"strength"},{"name":"Seated leg raises","sets":"3","reps":"15","rest":"45s","intensity":"Low","type":"strength"}]},"wednesday":{"focus":"Active rest","exercises":[{"name":"Gentle yoga — sun salutations","sets":"1","reps":"15 minutes","rest":"None","intensity":"Low","type":"yoga"}]},"thursday":{"focus":"Cardio walk","exercises":[{"name":"Brisk walking","sets":"1","reps":"25 minutes","rest":"None","intensity":"Low","type":"cardio"}]},"friday":{"focus":"Strength + Stretch","exercises":[{"name":"Resistance band rows","sets":"3","reps":"12","rest":"60s","intensity":"Low","type":"strength"},{"name":"Calf raises","sets":"3","reps":"20","rest":"30s","intensity":"Low","type":"strength"},{"name":"Full body stretching","sets":"1","reps":"10 minutes","rest":"None","intensity":"Low","type":"stretching"}]},"saturday":{"focus":"Longer walk","exercises":[{"name":"Leisurely walk with hills","sets":"1","reps":"35 minutes","rest":"None","intensity":"Low","type":"cardio"}]},"sunday":{"focus":"Rest Day","exercises":[]}}',
        Rehab_Notes__c                = null,
        AI_Rationale__c               = 'Sarah has Type 2 Diabetes with a current BMI of 29.4 (overweight). Exercise is a cornerstone treatment for T2DM. Low intensity is prescribed because: (1) Blood sugar is not yet stabilised on Metformin, (2) High-intensity exercise can paradoxically raise blood glucose in poorly controlled diabetes. Post-meal walks are specifically recommended — 15-20 min walk after meals reduces post-prandial glucose spike by 20-30%. Weekly sessions of 5 x 30 min meet the ADA minimum of 150 min/week of moderate activity for diabetes management. Heart rate monitored to stay in fat-burning zone without stressing the cardiovascular system.'
    ),
    new Fitness_Plan__c(
        Patient__c                    = p2.Id,
        Plan_Name__c                  = 'Cardiac-Safe Hypertension Management Program',
        Status__c                     = 'Active',
        Generated_Date__c             = DateTime.now().addDays(-28),
        Version__c                    = 1,
        Intensity_Level__c            = 'Moderate',
        Weekly_Sessions__c            = 4,
        Session_Duration_min__c       = 40,
        Medical_Clearance_Required__c = false,
        Heart_Rate_Zones__c           = 'Min: 88 bpm  |  Target: 105-125 bpm  |  Max: 140 bpm (age 52, hypertension — conservative cap)',
        Exercises_to_Avoid__c         = 'Heavy weightlifting / max effort lifts (raises BP dangerously)\nIsometric exercises held > 30 seconds (planks, wall sits — causes BP spike)\nValsalva manoeuvre (holding breath while lifting)\nVery hot environments: hot tubs, saunas, hot yoga\nHigh-intensity competitive sports until BP is controlled\nRapid position changes (can cause hypotension on Amlodipine)',
        Weekly_Schedule__c            = '{"monday":{"focus":"Aerobic conditioning","exercises":[{"name":"Brisk walking or cycling","sets":"1","reps":"35 minutes","rest":"None","intensity":"Moderate","type":"cardio"},{"name":"Cool down walk","sets":"1","reps":"5 minutes","rest":"None","intensity":"Low","type":"cardio"}]},"tuesday":{"focus":"Light resistance training","exercises":[{"name":"Machine chest press","sets":"3","reps":"15","rest":"90s","intensity":"Low","type":"strength"},{"name":"Seated cable rows","sets":"3","reps":"15","rest":"90s","intensity":"Low","type":"strength"},{"name":"Leg press","sets":"3","reps":"15","rest":"90s","intensity":"Low","type":"strength"}]},"wednesday":{"focus":"Active recovery","exercises":[{"name":"Gentle swimming or water walking","sets":"1","reps":"30 minutes","rest":"None","intensity":"Low","type":"cardio"}]},"thursday":{"focus":"Rest","exercises":[]},"friday":{"focus":"Cardio intervals — gentle","exercises":[{"name":"Walk-jog intervals (2 min walk, 1 min slow jog)","sets":"10","reps":"3 minutes each","rest":"None","intensity":"Moderate","type":"cardio"}]},"saturday":{"focus":"Outdoor activity","exercises":[{"name":"Cycling or brisk walk outdoors","sets":"1","reps":"40 minutes","rest":"None","intensity":"Moderate","type":"cardio"}]},"sunday":{"focus":"Rest","exercises":[]}}',
        Rehab_Notes__c                = 'Measure blood pressure BEFORE exercise. If systolic > 180 mmHg, do not exercise and contact Dr. Okafor. If systolic < 90 mmHg (Amlodipine can cause low BP), sit and hydrate first. Rise slowly from lying/sitting positions.',
        AI_Rationale__c               = 'James has Essential Hypertension being treated with triple medication therapy (Lisinopril + Amlodipine + Rosuvastatin). Regular aerobic exercise is clinically proven to reduce systolic BP by 5-8 mmHg independently of medication. Key contraindications: Amlodipine causes vasodilation — rapid position changes can cause orthostatic hypotension; heavy isometric exercise (planks, heavy lifts) causes dangerous BP spikes in hypertensive patients. Target heart rate capped conservatively at 140 bpm given uncontrolled BP history. Swimming is particularly cardiac-friendly due to horizontal position reducing cardiac preload.'
    ),
    new Fitness_Plan__c(
        Patient__c                    = p3.Id,
        Plan_Name__c                  = 'Gentle Thyroid Recovery Program',
        Status__c                     = 'Active',
        Generated_Date__c             = DateTime.now().addDays(-5),
        Version__c                    = 1,
        Intensity_Level__c            = 'Low',
        Weekly_Sessions__c            = 3,
        Session_Duration_min__c       = 25,
        Medical_Clearance_Required__c = false,
        Heart_Rate_Zones__c           = 'Min: 90 bpm  |  Target: 100-120 bpm  |  Max: 130 bpm (conservative — hypothyroid heart rate may be slow initially)',
        Exercises_to_Avoid__c         = 'High-intensity exercise before Levothyroxine dose is stabilised (first 6-8 weeks) — cardiac arrhythmia risk\nMarathon running or extreme endurance exercise (depletes thyroid reserves)\nExercising without eating — hypoglycaemia risk in hypothyroid patients',
        Weekly_Schedule__c            = '{"monday":{"focus":"Gentle walking","exercises":[{"name":"Easy flat walk outdoors","sets":"1","reps":"20 minutes","rest":"None","intensity":"Low","type":"cardio"}]},"wednesday":{"focus":"Restorative yoga","exercises":[{"name":"Yin yoga or restorative yoga","sets":"1","reps":"25 minutes","rest":"None","intensity":"Low","type":"yoga"},{"name":"Breathing exercises","sets":"1","reps":"5 minutes","rest":"None","intensity":"Low","type":"stretching"}]},"friday":{"focus":"Light movement","exercises":[{"name":"Gentle swimming","sets":"1","reps":"20 minutes","rest":"None","intensity":"Low","type":"cardio"},{"name":"Full-body stretch","sets":"1","reps":"10 minutes","rest":"None","intensity":"Low","type":"stretching"}]},"tuesday":{"focus":"Rest","exercises":[]},"thursday":{"focus":"Rest","exercises":[]},"saturday":{"focus":"Rest or light walk","exercises":[{"name":"Optional gentle walk if energy allows","sets":"1","reps":"15 minutes","rest":"None","intensity":"Low","type":"cardio"}]},"sunday":{"focus":"Rest","exercises":[]}}',
        Rehab_Notes__c                = 'PHASE 1 (Weeks 1-8): Focus on very gentle movement only. Fatigue and low energy are expected while Levothyroxine dose is optimised. Do not push through severe fatigue — rest is therapeutic. Listen to your body. PHASE 2 (after 8 weeks, once TSH normalises): Gradually increase intensity to moderate. Resume normal activity levels.',
        AI_Rationale__c               = 'Priya has newly diagnosed Hypothyroidism with Hashimoto\'s thyroiditis. The thyroid is under-functioning, meaning energy production is compromised at the cellular level. Levothyroxine requires 6-8 weeks to reach therapeutic steady state. During this period: low-intensity exercise only to avoid cardiovascular strain on an under-optimised thyroid. Gentle yoga is specifically beneficial for Hashimoto\'s — reduces cortisol (which suppresses thyroid function) and supports immune regulation. Once TSH normalises, exercise intensity can increase significantly.'
    )
};
insert allFitnessPlans;
// System.debug('✅ Fitness Plans created.');

// ─── STEP 9: CREATE SYMPTOM CHECKS ───────────────────────────────────────────

List<Symptom_Check__c> allSymptoms = new List<Symptom_Check__c>{
    new Symptom_Check__c(
        Patient__c            = p1.Id,
        Check_Date__c         = DateTime.now().addDays(-5),
        Reported_Symptoms__c  = 'Mild nausea and stomach upset every morning for the past 3 days, especially 30 minutes after taking my morning Metformin. No vomiting. Slight metallic taste in mouth.',
        Symptom_Duration__c   = '3 days',
        Severity_Level__c     = 'Mild',
        AI_Assessment__c      = 'The reported symptoms (nausea, stomach upset, metallic taste) are classic and very common side effects of Metformin, particularly in the first 2-4 weeks of therapy. This is almost certainly medication-related rather than a new illness. Metformin GI side effects affect up to 30% of new users and typically resolve within 2-4 weeks as the body adjusts.',
        Red_Flags__c          = null,
        Recommended_Action__c = 'Monitor',
        May_Be_Side_Effect__c = true,
        Doctor_Notified__c    = false
    ),
    new Symptom_Check__c(
        Patient__c            = p2.Id,
        Check_Date__c         = DateTime.now().addDays(-10),
        Reported_Symptoms__c  = 'Both ankles have been swelling since I started my new blood pressure tablets 3 weeks ago. Worse at end of the day, better in the morning after sleeping. No pain. No redness or warmth.',
        Symptom_Duration__c   = '3 weeks',
        Severity_Level__c     = 'Mild',
        AI_Assessment__c      = 'Bilateral ankle oedema (swelling) is a very well-known and expected side effect of Amlodipine (calcium channel blocker), affecting 5-10% of patients. It is caused by vasodilation in the small blood vessels of the legs. The pattern described (worse at day end, better in morning) is characteristic of dependent oedema — gravity dependent, not cardiac. This is not dangerous but can be uncomfortable.',
        Red_Flags__c          = 'If swelling becomes painful, spreads above the knee, or is accompanied by shortness of breath, this could indicate heart failure — seek immediate care.',
        Recommended_Action__c = 'Monitor',
        May_Be_Side_Effect__c = true,
        Doctor_Notified__c    = false
    ),
    new Symptom_Check__c(
        Patient__c            = p3.Id,
        Check_Date__c         = DateTime.now().addDays(-3),
        Reported_Symptoms__c  = 'Extreme tiredness all the time — I can barely get through a workday. Feeling very cold even when others are warm. Hair seems to be falling out more than usual. Been like this since diagnosis but seems the same or slightly better. Started Levothyroxine 1 week ago.',
        Symptom_Duration__c   = 'More than 2 weeks',
        Severity_Level__c     = 'Moderate',
        AI_Assessment__c      = 'These symptoms (fatigue, cold intolerance, hair loss) are classic features of Hypothyroidism itself, not new side effects. It is completely normal and expected that these symptoms will persist or even temporarily worsen in the first week of Levothyroxine — the medication takes 6-8 weeks to reach therapeutic steady state in the body. Hair loss during early hypothyroidism is a stress response from the thyroid deficiency period, not from the medication. It typically stops and reverses once TSH normalises.',
        Red_Flags__c          = 'If you experience palpitations, chest pain, or extreme anxiety — this could indicate the dose is too high. Report to Dr. Rao immediately.',
        Recommended_Action__c = 'Monitor',
        May_Be_Side_Effect__c = false,
        Doctor_Notified__c    = false
    )
};
insert allSymptoms;
// System.debug('✅ Symptom Checks created.');

// ─── STEP 10: CREATE HEALTH HISTORY EVENTS ───────────────────────────────────

List<Health_History__c> allHistory = new List<Health_History__c>{
    // Sarah — history events
    new Health_History__c(Patient__c = p1.Id, Event_Type__c = 'Prescription Uploaded',  Event_Date__c = DateTime.now().addDays(-14), Event_Description__c = 'Prescription uploaded: sarah_johnson_prescription_march2025.pdf — prescribed by Dr. Amanda Clarke'),
    new Health_History__c(Patient__c = p1.Id, Event_Type__c = 'Condition Diagnosed',     Event_Date__c = DateTime.now().addDays(-14), Event_Description__c = 'Type 2 Diabetes Mellitus recorded from prescription'),
    new Health_History__c(Patient__c = p1.Id, Event_Type__c = 'Plan Generated',          Event_Date__c = DateTime.now().addDays(-12), Event_Description__c = 'Nutrition Plan "Diabetic-Friendly Vegetarian Nutrition Plan" (v1) generated'),
    new Health_History__c(Patient__c = p1.Id, Event_Type__c = 'Plan Generated',          Event_Date__c = DateTime.now().addDays(-12), Event_Description__c = 'Fitness Plan "Diabetic Weight Loss Program — Low Impact" (v1) generated'),
    new Health_History__c(Patient__c = p1.Id, Event_Type__c = 'Symptom Check',           Event_Date__c = DateTime.now().addDays(-5),  Event_Description__c = 'Symptom check saved — Severity: Mild — Symptoms: Nausea and stomach upset after Metformin'),
    new Health_History__c(Patient__c = p1.Id, Event_Type__c = 'Precaution Updated',      Event_Date__c = DateTime.now().addDays(-3),  Event_Description__c = 'Daily AI precaution analysis completed',
        AI_Precautions__c = '{"criticalPrecautions":[{"category":"Medication","precaution":"Never eat grapefruit — Atorvastatin interaction is dangerous","reason":"Grapefruit inhibits CYP3A4 enzyme, causing Atorvastatin accumulation"},{"category":"Medication","precaution":"Take Metformin strictly with food to prevent GI side effects","reason":"Recent nausea symptom check confirms GI sensitivity"},{"category":"Nutrition","precaution":"Keep carbohydrate intake consistent — 45-60g per meal","reason":"Type 2 Diabetes requires glycaemic stability"},{"category":"Nutrition","precaution":"Ensure daily B12 from eggs or dairy","reason":"Metformin reduces B12 absorption long-term"}],"recurringPatterns":["GI sensitivity to Metformin noted"],"trendsToWatch":["Blood sugar control needs monitoring — HbA1c 7.8%"],"positiveProgress":["Patient completed prescription upload and plan generation"]}'),

    // James — history events
    new Health_History__c(Patient__c = p2.Id, Event_Type__c = 'Prescription Uploaded',  Event_Date__c = DateTime.now().addDays(-30), Event_Description__c = 'Prescription uploaded: james_martinez_prescription_feb2025.xlsx — prescribed by Dr. Kevin Okafor'),
    new Health_History__c(Patient__c = p2.Id, Event_Type__c = 'Condition Diagnosed',     Event_Date__c = DateTime.now().addDays(-30), Event_Description__c = 'Essential Hypertension recorded from prescription'),
    new Health_History__c(Patient__c = p2.Id, Event_Type__c = 'Plan Generated',          Event_Date__c = DateTime.now().addDays(-28), Event_Description__c = 'Nutrition Plan "DASH Diet for Hypertension & Cholesterol Management" (v1) generated'),
    new Health_History__c(Patient__c = p2.Id, Event_Type__c = 'Plan Generated',          Event_Date__c = DateTime.now().addDays(-28), Event_Description__c = 'Fitness Plan "Cardiac-Safe Hypertension Management Program" (v1) generated'),
    new Health_History__c(Patient__c = p2.Id, Event_Type__c = 'Symptom Check',           Event_Date__c = DateTime.now().addDays(-10), Event_Description__c = 'Symptom check saved — Severity: Mild — Symptoms: Bilateral ankle swelling on Amlodipine'),

    // Priya — history events
    new Health_History__c(Patient__c = p3.Id, Event_Type__c = 'Prescription Uploaded',  Event_Date__c = DateTime.now().addDays(-7),  Event_Description__c = 'Prescription uploaded: priya_sharma_prescription_april2025.pdf — prescribed by Dr. Sunita Rao'),
    new Health_History__c(Patient__c = p3.Id, Event_Type__c = 'Condition Diagnosed',     Event_Date__c = DateTime.now().addDays(-7),  Event_Description__c = 'Hypothyroidism recorded from prescription — Hashimoto\'s thyroiditis suspected'),
    new Health_History__c(Patient__c = p3.Id, Event_Type__c = 'Plan Generated',          Event_Date__c = DateTime.now().addDays(-5),  Event_Description__c = 'Nutrition Plan "Thyroid-Supportive Gluten-Free Nutrition Plan" (v1) generated'),
    new Health_History__c(Patient__c = p3.Id, Event_Type__c = 'Plan Generated',          Event_Date__c = DateTime.now().addDays(-5),  Event_Description__c = 'Fitness Plan "Gentle Thyroid Recovery Program" (v1) generated'),
    new Health_History__c(Patient__c = p3.Id, Event_Type__c = 'Symptom Check',           Event_Date__c = DateTime.now().addDays(-3),  Event_Description__c = 'Symptom check saved — Severity: Moderate — Symptoms: Fatigue, cold intolerance, hair loss (expected Hypothyroid symptoms during dose stabilisation)')
};
insert allHistory;
    System.debug('✅ Health History events created: ' + allHistory.size() + ' records.');

// ─── FINAL SUMMARY ────────────────────────────────────────────────────────────

/*System.debug('');
System.debug('════════════════════════════════════════');
System.debug('✅  TEST DATA CREATION COMPLETE');
System.debug('════════════════════════════════════════');
System.debug('');
System.debug('3 PATIENT PROFILES:');
System.debug('  • Sarah Johnson  (ID: ' + p1.Id + ') — Type 2 Diabetes, Vegetarian');
System.debug('  • James Martinez (ID: ' + p2.Id + ') — Hypertension + High Cholesterol');
System.debug('  • Priya Sharma   (ID: ' + p3.Id + ') — Hypothyroidism (Hashimoto\'s)');
System.debug('');
System.debug('RECORDS CREATED PER PATIENT:');
System.debug('  • 1 Prescription__c (pre-parsed, status = Parsed)');
System.debug('  • 2-3 Medicine__c records with full restrictions + AI impact');
System.debug('  • 1-2 Health_Condition__c records');
System.debug('  • 1 Medical_Record__c with lab results');
System.debug('  • 1 Nutrition_Plan__c (Active, v1, with full meal plan)');
System.debug('  • 1 Fitness_Plan__c  (Active, v1, with weekly schedule)');
System.debug('  • 1 Symptom_Check__c (past check with AI assessment)');
System.debug('  • 4-6 Health_History__c events');
System.debug('');
System.debug('SUGGESTED FIRST TESTS:');
System.debug('  1. Open Sarah Johnson\'s record → Health Dashboard → View plans');
System.debug('  2. Ask agent: "What should Sarah eat for breakfast?"');
System.debug('  3. Symptom check: "I have nausea after my morning Metformin"');
System.debug('  4. Open James Martinez\'s record → Check ankle swelling symptom history');
System.debug('  5. Open Priya Sharma\'s record → Review Levothyroxine timing precautions');
*/