/**
 * EinsteinPromptService
 * HTTP service for all Einstein Prompt Builder API calls.
 *
 * FIX: "JSON_PARSER_ERROR: Unrecognized field \"inputs\""
 *
 * Root cause: The Prompt Template Generations API requires the body shape:
 *   {
 *     "inputParams": {
 *       "valueMap": {
 *         "Input:paramName": { "value": "..." }
 *       }
 *     },
 *     "additionalConfig": {
 *       "numGenerations": 1,
 *       "temperature":    0.1,
 *       "maxTokens":      2048,
 *       "enablePII":      false
 *     }
 *   }
 *
 * The previous version sent { "inputs": [...] } which is the wrong format
 * and causes a 400 JSON_PARSER_ERROR.
 *
 * Named Credential required: Salesforce_Connect
 *   URL: https://yourorgdomain.my.salesforce.com
 *   Auth: OAuth 2.0 (Salesforce provider)
 *
 * API Endpoint:
 *   POST /services/data/v61.0/einstein/prompt-templates/{templateName}/generations
 */
public with sharing class EinsteinPromptService {

    private static final String API_VERSION  = 'v61.0';

    // Base path appended to the Named Credential URL
    private static final String BASE_PATH =
        '/services/data/' + API_VERSION
        + '/einstein/prompt-templates/';

    // ─────────────────────────────────────────────────────────────────────────
    // PUBLIC NAMED METHODS
    // ─────────────────────────────────────────────────────────────────────────

    public static String structurePrescription(String rawText) {
        return callPromptTemplatePublicAI(
            'Structure_Prescription_Text',
            new Map<String, String>{ 'rawText' => rawText }
        );
    }

    public static String generateNutritionPlan(Id patientId, Id prescriptionId) {
        String context = PatientDataBuilder.buildAIContext(
            PatientDataBuilder.getFullProfile(patientId), prescriptionId);
        return callPromptTemplatePublicAI(
            'Generate_Nutrition_Plan',
            new Map<String, String>{ 'patientContext' => context }
        );
    }

    public static String generateFitnessPlan(Id patientId, Id prescriptionId) {
        String context = PatientDataBuilder.buildAIContext(
            PatientDataBuilder.getFullProfile(patientId), prescriptionId);
        return callPromptTemplatePublicAI(
            'Generate_Fitness_Plan',
            new Map<String, String>{ 'patientContext' => context }
        );
    }

    public static String analyzeSymptoms(Id symptomCheckId) {
        Symptom_Check__c sc = [
            SELECT Reported_Symptoms__c, Symptom_Duration__c, Patient__c
            FROM Symptom_Check__c WHERE Id = :symptomCheckId
        ];
        List<Medicine__c> meds = [
            SELECT Medicine_Name__c, Side_Effects__c, Dosage__c
            FROM Medicine__c
            WHERE Prescription__r.Patient__c = :sc.Patient__c
            AND   Is_Active__c = true
        ];

        Map<String, String> symptomMap = new Map<String, String>();
        symptomMap.put('symptoms', sc.Reported_Symptoms__c); 
        
        ConnectApi.WrappedValue symptomWrappedValueMap = new ConnectApi.WrappedValue();
        symptomWrappedValueMap.value = symptomMap;

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();
        inputParams.put('Input:symptoms', symptomWrappedValueMap);

        //---------------

        Map<String, String> durationMap = new Map<String, String>();
        durationMap.put('duration', sc.Symptom_Duration__c != null ? sc.Symptom_Duration__c : 'Not specified');
        
        ConnectApi.WrappedValue durationWrappedValueMap = new ConnectApi.WrappedValue();
        durationWrappedValueMap.value = durationMap;
        
        inputParams.put('Input:duration', durationWrappedValueMap);

        //---------------

        Map<String, String> medicationsMap = new Map<String, String>();
        medicationsMap.put('medications', JSON.serialize(meds));
        
        ConnectApi.WrappedValue medicationsWrappedValueMap = new ConnectApi.WrappedValue();
        medicationsWrappedValueMap.value = medicationsMap;
        
        inputParams.put('Input:medications', medicationsWrappedValueMap);


        /*Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>{
            'Input:symptoms' => sc.Reported_Symptoms__c,
            'Input:duration' => sc.Symptom_Duration__c != null
                                 ? sc.Symptom_Duration__c : 'Not specified',
            'Input:medications' => JSON.serialize(meds)
        };*/

        return invokePrompt(
            'Analyze_Symptoms',
            inputParams
        );
    }

    public static String invokePrompt(String promptTemplateDeveloperName, Map<String, ConnectApi.WrappedValue> inputParams){

        // Prepare input for generating prompt template
        ConnectApi.EinsteinPromptTemplateGenerationsInput promptGenerationsInput = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
    
        // Set hyper parameters
        promptGenerationsInput.inputParams = inputParams;
        promptGenerationsInput.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        promptGenerationsInput.additionalConfig.numGenerations = 1;
        promptGenerationsInput.additionalConfig.enablePiiMasking = true;
        promptGenerationsInput.additionalConfig.applicationName = 'PromptTemplateGenerationsInvocable';

        // Set if it's a preview or not
        promptGenerationsInput.isPreview = false;

        // Call the service to generate messages for the prompt template
        ConnectApi.EinsteinPromptTemplateGenerationsRepresentation generationsOutput = ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(promptTemplateDeveloperName, promptGenerationsInput);

        // Consume response
        ConnectApi.EinsteinLLMGenerationItemOutput response = generationsOutput.generations[0];    
        return response.text;
    }

    public static String callPromptTemplatePublicAIContent(String templateName,
            Map<String, Id> inputs){
        if (inputs != null) {
            Map<String, ConnectApi.WrappedValue> wrappedInputParams = new Map<String, ConnectApi.WrappedValue>();
            for (String key : inputs.keySet()) {
                Id val = inputs.get(key);
                ConnectApi.WrappedValue wrappedValue = new ConnectApi.WrappedValue();
                wrappedValue.value = val;
                wrappedInputParams.put('Input:' + key, wrappedValue);
            }
            return invokePrompt(templateName, wrappedInputParams);
        } else {
            return invokePrompt(templateName, new Map<String, ConnectApi.WrappedValue>());
        
        }

    }

    public static String callPromptTemplatePublicAI(String templateName,
            Map<String, String> inputs){
        if (inputs != null) {
            Map<String, ConnectApi.WrappedValue> wrappedInputParams = new Map<String, ConnectApi.WrappedValue>();
            for (String key : inputs.keySet()) {
                String val = inputs.get(key);
                ConnectApi.WrappedValue wrappedValue = new ConnectApi.WrappedValue();
                wrappedValue.value = val != null ? val : '';
                wrappedInputParams.put('Input:' + key, wrappedValue);
            }
            return invokePrompt(templateName, wrappedInputParams);
        } else {
            return invokePrompt(templateName, new Map<String, ConnectApi.WrappedValue>());
        
        }

    }

    

    // ─────────────────────────────────────────────────────────────────────────
    // CUSTOM EXCEPTION
    // ─────────────────────────────────────────────────────────────────────────

    public class EinsteinCalloutException extends Exception {}
}