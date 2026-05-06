# ─────────────────────────────────────────────────────────────────────────────
# Salesforce Health & Wellness Platform
# SFDX Project Structure — Complete File Manifest
# Deploy with: sf project deploy start --source-dir force-app
# ─────────────────────────────────────────────────────────────────────────────

force-app/
└── main/
    └── default/
        │
        ├── objects/                              # Custom Object Metadata
        │   ├── Patient_Profile__c/
        │   │   └── Patient_Profile__c.object-meta.xml
        │   ├── Medical_Record__c/
        │   │   └── Medical_Record__c.object-meta.xml
        │   ├── Prescription__c/
        │   │   └── Prescription__c.object-meta.xml
        │   ├── Medicine__c/
        │   │   └── Medicine__c.object-meta.xml
        │   ├── Health_Condition__c/
        │   │   └── Health_Condition__c.object-meta.xml       ✅ PROVIDED
        │   ├── Nutrition_Plan__c/
        │   │   └── Nutrition_Plan__c.object-meta.xml
        │   ├── Fitness_Plan__c/
        │   │   └── Fitness_Plan__c.object-meta.xml
        │   ├── Symptom_Check__c/
        │   │   └── Symptom_Check__c.object-meta.xml
        │   └── Health_History__c/
        │       └── Health_History__c.object-meta.xml         ✅ PROVIDED
        │
        ├── classes/                              # Apex Classes
        │   │
        │   ├── # ── Service Layer ──────────────────────────────────────────
        │   ├── EinsteinPromptService.cls         ✅ PROVIDED
        │   ├── EinsteinPromptService.cls-meta.xml
        │   ├── PatientDataBuilder.cls            ✅ PROVIDED (blueprint doc)
        │   ├── PatientDataBuilder.cls-meta.xml
        │   ├── HealthHistoryService.cls          ✅ PROVIDED
        │   ├── HealthHistoryService.cls-meta.xml
        │   │
        │   ├── # ── Parsers ────────────────────────────────────────────────
        │   ├── PrescriptionParserService.cls     ✅ PROVIDED (blueprint doc)
        │   ├── PrescriptionParserService.cls-meta.xml
        │   ├── ExcelParserUtil.cls               ✅ PROVIDED
        │   ├── ExcelParserUtil.cls-meta.xml
        │   │
        │   ├── # ── Builders ───────────────────────────────────────────────
        │   ├── MedicineBuilder.cls               ✅ PROVIDED
        │   ├── MedicineBuilder.cls-meta.xml
        │   ├── HealthConditionBuilder.cls        ✅ PROVIDED
        │   ├── HealthConditionBuilder.cls-meta.xml
        │   ├── NutritionPlanBuilder.cls          ✅ PROVIDED
        │   ├── NutritionPlanBuilder.cls-meta.xml
        │   ├── FitnessPlanBuilder.cls            ✅ PROVIDED
        │   ├── FitnessPlanBuilder.cls-meta.xml
        │   │
        │   ├── # ── Orchestrators ──────────────────────────────────────────
        │   ├── HealthPlanOrchestrator.cls        ✅ PROVIDED (blueprint doc)
        │   ├── HealthPlanOrchestrator.cls-meta.xml
        │   ├── MedicineEnrichmentJob.cls         ✅ PROVIDED
        │   ├── MedicineEnrichmentJob.cls-meta.xml
        │   │
        │   ├── # ── LWC Apex Controllers ───────────────────────────────────
        │   ├── FileUploadController.cls          ✅ PROVIDED
        │   ├── FileUploadController.cls-meta.xml
        │   ├── NutritionPlanController.cls       ✅ PROVIDED
        │   ├── NutritionPlanController.cls-meta.xml
        │   ├── FitnessPlanController.cls         ✅ PROVIDED
        │   ├── FitnessPlanController.cls-meta.xml
        │   ├── SymptomCheckController.cls        ✅ PROVIDED
        │   ├── SymptomCheckController.cls-meta.xml
        │   ├── HealthHistoryController.cls       ✅ PROVIDED
        │   ├── HealthHistoryController.cls-meta.xml
        │   ├── PatientDashboardController.cls    ✅ PROVIDED
        │   ├── PatientDashboardController.cls-meta.xml
        │   │
        │   ├── # ── Agentforce Actions ─────────────────────────────────────
        │   ├── AgentforceHealthActions.cls       ✅ PROVIDED (blueprint doc)
        │   ├── AgentforceHealthActions.cls-meta.xml
        │   │
        │   └── # ── Test Classes ───────────────────────────────────────────
        │       ├── ExcelParserUtilTest.cls               ✅ PROVIDED
        │       ├── ExcelParserUtilTest.cls-meta.xml
        │       ├── HealthPlatformFullTestSuite.cls       ✅ PROVIDED
        │       └── HealthPlatformFullTestSuite.cls-meta.xml
        │
        ├── lwc/                                  # Lightning Web Components
        │   ├── healthDashboard/                  ✅ PROVIDED (HTML+JS+CSS+meta)
        │   ├── prescriptionUploader/             ✅ PROVIDED (blueprint doc)
        │   ├── nutritionPlanViewer/              ✅ PROVIDED (HTML+JS+CSS+meta)
        │   ├── fitnessPlanViewer/                ✅ PROVIDED (HTML+JS+CSS+meta)
        │   ├── symptomChecker/                   ✅ PROVIDED (HTML+JS+CSS+meta)
        │   └── healthHistoryTimeline/            ✅ PROVIDED (HTML+JS+CSS+meta)
        │
        ├── flows/                                # Salesforce Flows (XML)
        │   ├── Prescription_Upload_Handler.flow-meta.xml
        │   ├── Prescription_Parse_Trigger.flow-meta.xml
        │   ├── Health_Plan_Generator.flow-meta.xml
        │   ├── Symptom_Check_Processor.flow-meta.xml
        │   ├── Severity_Alert_Flow.flow-meta.xml
        │   ├── History_Tracker_Flow.flow-meta.xml
        │   ├── Plan_Version_Manager.flow-meta.xml
        │   └── Daily_Precaution_Scheduler.flow-meta.xml
        │
        ├── permissionsets/
        │   ├── HealthPlatform_Admin.permissionset-meta.xml
        │   └── HealthPlatform_Patient.permissionset-meta.xml ✅ PROVIDED (blueprint doc)
        │
        ├── namedCredentials/
        │   ├── Salesforce_Connect.namedCredential-meta.xml
        │   └── Einstein_Vision.namedCredential-meta.xml
        │
        ├── remoteSiteSettings/
        │   └── Einstein_API.remoteSite-meta.xml
        │
        └── aiPromptTemplates/                    # Einstein Prompt Templates
            ├── Structure_Prescription_Text.aiPromptTemplate-meta.xml
            ├── Generate_Nutrition_Plan.aiPromptTemplate-meta.xml
            ├── Generate_Fitness_Plan.aiPromptTemplate-meta.xml
            ├── Analyze_Symptoms.aiPromptTemplate-meta.xml
            ├── Generate_Precautions_From_History.aiPromptTemplate-meta.xml
            ├── Medicine_Nutrition_Impact.aiPromptTemplate-meta.xml
            └── Condition_Impact_Analysis.aiPromptTemplate-meta.xml


# ─────────────────────────────────────────────────────────────────────────────
# DEPLOYMENT ORDER (respect dependencies)
# ─────────────────────────────────────────────────────────────────────────────
# Step 1  → Named Credentials + Remote Site Settings
# Step 2  → Custom Objects (all 9, in this order):
#            Patient_Profile__c → Prescription__c → Medicine__c
#            → Health_Condition__c → Medical_Record__c
#            → Nutrition_Plan__c → Fitness_Plan__c
#            → Symptom_Check__c → Health_History__c
# Step 3  → Permission Sets
# Step 4  → Apex Classes (service layer first, then builders, then controllers)
# Step 5  → Einstein Prompt Templates (activate each manually after deploy)
# Step 6  → Agentforce Agent (create in UI, link Actions)
# Step 7  → Flows (activate in order listed above)
# Step 8  → LWC components
# Step 9  → Add healthDashboard to Lightning App Page via App Builder
# Step 10 → Run test suite: sf apex run test --class-names HealthPlatformFullTestSuite
#            Minimum 85% coverage required before production push


# ─────────────────────────────────────────────────────────────────────────────
# SFDX COMMANDS QUICK REFERENCE
# ─────────────────────────────────────────────────────────────────────────────

# Authenticate to sandbox
sf org login web --instance-url https://test.salesforce.com --alias health-sandbox

# Deploy all metadata
sf project deploy start --source-dir force-app --target-org health-sandbox

# Run tests
sf apex run test --class-names HealthPlatformFullTestSuite,ExcelParserUtilTest \
  --target-org health-sandbox --result-format human --synchronous

# Check coverage
sf apex run test --code-coverage --target-org health-sandbox

# Deploy to production (after sandbox validation)
sf project deploy start --source-dir force-app \
  --target-org production --test-level RunSpecifiedTests \
  --tests HealthPlatformFullTestSuite ExcelParserUtilTest