/**
 * FileUploadControllerTest
 * Covers FileUploadController — all @AuraEnabled methods.
 * Uses StaticResourceCalloutMock for the async ParseJob chain.
 */
@isTest
private class FileUploadControllerTest {

    // ── Mock HTTP — intercepts Einstein callouts from ParseJob chain ─────────
    private class EinsteinMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"generations":[{"text":"'
                + '{\\"prescribingDoctor\\":\\"Dr. Mock\\",'
                + '\\"prescriptionDate\\":\\"2025-01-01\\",'
                + '\\"diagnosis\\":\\"Hypertension\\",'
                + '\\"icd10Code\\":\\"I10\\",'
                + '\\"medicines\\":[{\\"name\\":\\"Amlodipine\\",'
                + '\\"dosage\\":\\"5mg\\",\\"frequency\\":\\"Once daily\\",'
                + '\\"duration\\":\\"90 days\\"}],'
                + '\\"clinicalNotes\\":\\"Monitor BP\\"}"}]}');
            return res;
        }
    }

    // ── Test data ────────────────────────────────────────────────────────────

    @TestSetup
    static void makeData() {
        Patient_Profile__c patient = new Patient_Profile__c(
            First_Name__c     = 'Upload',
            Last_Name__c      = 'Test',
            Date_of_Birth__c  = Date.newInstance(1990, 1, 1),
            Gender__c         = 'Female',
            Height_cm__c      = 165,
            Weight_kg__c      = 65,
            Activity_Level__c = 'Light',
            Fitness_Goal__c   = 'Maintenance',
            AI_Consent__c     = true,
            Status__c         = 'Active'
        );
        insert patient;
    }

    // ── 1. getPatientConsent ─────────────────────────────────────────────────

    @isTest
    static void testGetPatientConsent_true() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Test.startTest();
        Boolean consent = FileUploadController.getPatientConsent(p.Id);
        Test.stopTest();
        System.assert(consent, 'Consent should be true');
    }

    @isTest
    static void testGetPatientConsent_false() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        p.AI_Consent__c = false;
        update p;
        Test.startTest();
        Boolean consent = FileUploadController.getPatientConsent(p.Id);
        Test.stopTest();
        System.assert(!consent, 'Consent should be false');
    }

    // ── 2. uploadAndLink — base64 path ───────────────────────────────────────

    @isTest
    static void testUploadAndLink_base64Path() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];

        // Minimal PDF header base64 (just enough bytes for ContentVersion insert)
        String minimalPdfBase64 = EncodingUtil.base64Encode(
            Blob.valueOf('%PDF-1.4 fake content for testing'));

        Test.setMock(HttpCalloutMock.class, new EinsteinMock());
        Test.startTest();
        Id rxId = FileUploadController.uploadAndLink(
            p.Id,
            'test_prescription.pdf',
            'PDF',
            null,               // no ContentDocumentId — triggers base64 path
            minimalPdfBase64
        );
        Test.stopTest();

        System.assertNotEquals(null, rxId, 'Should return a Prescription Id');
        Prescription__c rx = [
            SELECT File_Name__c, Parse_Status__c, Patient__c
            FROM Prescription__c WHERE Id = :rxId
        ];
        System.assertEquals('test_prescription.pdf', rx.File_Name__c);
        System.assertEquals(p.Id, rx.Patient__c);
        // ParseJob is async — status starts as Pending until Queueable runs
        System.assert(
            rx.Parse_Status__c == 'Pending' || rx.Parse_Status__c == 'Parsing',
            'Status should be Pending or Parsing after upload'
        );
    }

    // ── 3. uploadAndLink — no consent ────────────────────────────────────────

    @isTest
    static void testUploadAndLink_noConsent() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        p.AI_Consent__c = false;
        update p;

        Test.startTest();
        try {
            FileUploadController.uploadAndLink(p.Id, 'rx.pdf', 'PDF', null, 'dGVzdA==');
            System.assert(false, 'Should have thrown AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('consent'),
                'Exception should mention consent');
        }
        Test.stopTest();
    }

    // ── 4. uploadAndLink — ContentDocument path (SF native uploader) ─────────

    @isTest
    static void testUploadAndLink_contentDocumentPath() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];

        // Create a real ContentVersion to get a ContentDocumentId
        ContentVersion cv = new ContentVersion(
            Title        = 'rx_test.pdf',
            PathOnClient = 'rx_test.pdf',
            VersionData  = Blob.valueOf('fake pdf content')
        );
        insert cv;
        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;

        Test.setMock(HttpCalloutMock.class, new EinsteinMock());
        Test.startTest();
        Id rxId = FileUploadController.uploadAndLink(
            p.Id, 'rx_test.pdf', 'PDF', docId, null);
        Test.stopTest();

        System.assertNotEquals(null, rxId);
        List<ContentDocumentLink> links = [
            SELECT Id FROM ContentDocumentLink
            WHERE ContentDocumentId = :docId AND LinkedEntityId = :rxId
        ];
        System.assertEquals(1, links.size(), 'ContentDocumentLink should be created');
    }

    // ── 5. pollStatus ────────────────────────────────────────────────────────

    @isTest
    static void testPollStatus() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx = new Prescription__c(
            Patient__c      = p.Id,
            File_Name__c    = 'poll_test.pdf',
            File_Type__c    = 'PDF',
            Parse_Status__c = 'Parsing',
            File_Content_Document_Id__c = '0680000000000001AAA',
            Upload_Date__c  = DateTime.now()
        );
        insert rx;

        Test.startTest();
        String status = FileUploadController.pollStatus(rx.Id);
        Test.stopTest();
        System.assertEquals('Parsing', status);
    }

    // ── 6. getPreviousPrescriptions ──────────────────────────────────────────

    @isTest
    static void testGetPreviousPrescriptions() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        List<Prescription__c> rxList = new List<Prescription__c>();
        for (Integer i = 0; i < 3; i++) {
            rxList.add(new Prescription__c(
                Patient__c             = p.Id,
                File_Name__c           = 'rx_' + i + '.pdf',
                File_Type__c           = 'PDF',
                Parse_Status__c        = 'Parsed',
                File_Content_Document_Id__c = '0680000000000001AAA',
                Upload_Date__c         = DateTime.now().addDays(-i)
            ));
        }
        insert rxList;

        Test.startTest();
        List<Prescription__c> results =
            FileUploadController.getPreviousPrescriptions(p.Id);
        Test.stopTest();

        System.assertEquals(3, results.size(), 'Should return 3 prescriptions');
    }

    // ── 7. getParsedSummary ──────────────────────────────────────────────────

    @isTest
    static void testGetParsedSummary() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx = new Prescription__c(
            Patient__c             = p.Id,
            File_Name__c           = 'summary_test.pdf',
            File_Type__c           = 'PDF',
            Parse_Status__c        = 'Parsed',
            File_Content_Document_Id__c = '0680000000000001AAA',
            Upload_Date__c         = DateTime.now(),
            Prescribing_Doctor__c  = 'Dr. Summary',
            Prescription_Date__c   = Date.today()
        );
        insert rx;

        Medicine__c med = new Medicine__c(
            Prescription__c  = rx.Id,
            Medicine_Name__c = 'Lisinopril',
            Dosage__c        = '10mg',
            Is_Active__c     = true
        );
        insert med;

        Test.startTest();
        FileUploadController.ParsedSummary summary =
            FileUploadController.getParsedSummary(rx.Id);
        Test.stopTest();

        System.assertEquals('Dr. Summary', summary.prescribingDoctor);
        System.assertEquals(1, summary.medicines.size());
        System.assertEquals('Lisinopril', summary.medicines[0].Medicine_Name__c);
    }

    // ── 8. getExtractedMedicines ─────────────────────────────────────────────

    @isTest
    static void testGetExtractedMedicines() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx = new Prescription__c(
            Patient__c             = p.Id,
            File_Name__c           = 'meds_test.pdf',
            File_Type__c           = 'PDF',
            Parse_Status__c        = 'Parsed',
            File_Content_Document_Id__c = '0680000000000002AAA',
            Upload_Date__c         = DateTime.now()
        );
        insert rx;

        List<Medicine__c> meds = new List<Medicine__c>{
            new Medicine__c(Prescription__c = rx.Id, Medicine_Name__c = 'Aspirin',
                            Dosage__c = '100mg', Is_Active__c = true),
            new Medicine__c(Prescription__c = rx.Id, Medicine_Name__c = 'Vitamin D',
                            Dosage__c = '1000IU', Is_Active__c = true)
        };
        insert meds;

        Test.startTest();
        List<Medicine__c> result = FileUploadController.getExtractedMedicines(rx.Id);
        Test.stopTest();

        System.assertEquals(2, result.size(), 'Should return 2 medicines');
    }

    // ── 9. getPrescriptionHeader ─────────────────────────────────────────────

    @isTest
    static void testGetPrescriptionHeader() {
        Patient_Profile__c p = [SELECT Id FROM Patient_Profile__c LIMIT 1];
        Prescription__c rx = new Prescription__c(
            Patient__c             = p.Id,
            File_Name__c           = 'header_test.xlsx',
            File_Type__c           = 'Excel',
            Parse_Status__c        = 'Parsed',
            File_Content_Document_Id__c = '0680000000000003AAA',
            Upload_Date__c         = DateTime.now(),
            Prescribing_Doctor__c  = 'Dr. Header',
            Prescription_Date__c   = Date.today()
        );
        insert rx;

        Test.startTest();
        Prescription__c header = FileUploadController.getPrescriptionHeader(rx.Id);
        Test.stopTest();

        System.assertEquals('Dr. Header', header.Prescribing_Doctor__c);
        System.assertEquals('header_test.xlsx', header.File_Name__c);
    }
}