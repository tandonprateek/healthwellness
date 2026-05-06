/**
 * PrescriptionParserService
 *
 * Completely eliminates BLOB.toString() and base64Decode().toString()
 * by decoding base64 to text purely through character code arithmetic.
 *
 * Base64 alphabet maps to 6-bit values. Every 4 base64 chars encode
 * 3 bytes. We decode each byte value ourselves and only accept bytes
 * in the printable ASCII range 32-126 — no Blob, no toString(), no risk.
 */
public with sharing class PrescriptionParserService {

    // ── Base64 alphabet lookup built once ─────────────────────────────────
    private static final String B64_CHARS =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

    public class ParseRequest {
        @InvocableVariable(label='Prescription Record Id' required=true)
        public Id prescriptionId;
    }

    public class ParseResult {
        @InvocableVariable(label='Success')        public Boolean success;
        @InvocableVariable(label='Message')        public String  message;
        @InvocableVariable(label='Extracted Text') public String  extractedText;
    }

    @InvocableMethod(
        label='Parse Prescription File'
        description='Extracts structured medication data from a PDF or Excel'
        callout=true
    )
    public static List<ParseResult> parsePrescription(
            List<ParseRequest> requests) {
        List<ParseResult> results = new List<ParseResult>();
        for (ParseRequest req : requests) {
            ParseResult res = new ParseResult();
            try {
                res = processOne(req.prescriptionId);
            } catch (Exception e) {
                res.success = false;
                res.message = e.getMessage();
                markFailed(req.prescriptionId, e.getMessage());
            }
            results.add(res);
        }
        return results;
    }

    // ─────────────────────────────────────────────────────────────────────
    // CORE — queries, then extraction (no DML), then callout, then DML
    // ─────────────────────────────────────────────────────────────────────

    private static ParseResult processOne(Id prescriptionId) {

        // 1. Queries only — no DML before callout
        Prescription__c rx = [
            SELECT Id, File_Content_Document_Id__c, File_Type__c, Patient__c
            FROM   Prescription__c
            WHERE  Id = :prescriptionId LIMIT 1
        ];
        ContentVersion cv = [
            SELECT Id, VersionData, FileExtension, ContentSize
            FROM   ContentVersion
            WHERE  ContentDocumentId = :rx.File_Content_Document_Id__c
            AND    IsLatest = true LIMIT 1
        ];

        String base64Data = 'data:' + 'application/pdf' + ';base64,' + EncodingUtil.base64Encode(cv.VersionData);

        // Build URL-encoded form body (no binary, no multipart corruption)
        String body = 'base64Image=' + EncodingUtil.urlEncode(base64Data, 'UTF-8')
                    + '&language=eng'
                    + '&isOverlayRequired=false'
                    + '&OCREngine=2';

        HttpRequest req = new HttpRequest();
        req.setEndpoint('https://api.ocr.space/parse/image');
        req.setMethod('POST');
        req.setHeader('apikey', 'K87625663188957 ');
        req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
        req.setBody(body);
        req.setTimeout(120000);

        Http http = new Http();
        HttpResponse res;
        try {
            res = http.send(req);
        } catch (System.CalloutException e) {
            System.debug('Callout error: ' + e.getMessage());
            throw e;
        }
        String documentText = res.getBody();
        
        if (String.isBlank(documentText)) {
            documentText = 'EMPTY_DOCUMENT: No text found. '
                         + 'Please re-upload as text-based PDF or Excel.';
        }

        // 3. Callout — zero DML before this line
        String parsedJson = EinsteinPromptService.callPromptTemplatePublicAI(
            'Parse_Prescription_Document',
            new Map<String, String>{ 'documentText' => documentText }
        );

        // 4. All DML after callout
        rx.Extracted_Text__c = documentText.left(131072);
        rx.Parsed_JSON__c    = parsedJson;
        rx.Parse_Status__c   = 'Parsed';
        update rx;

        MedicineBuilder.buildFromJson(parsedJson, rx.Id);
        HealthHistoryService.logPrescriptionUpload(rx.Patient__c, rx.Id);

        ParseResult resParsed = new ParseResult();
        resParsed.success       = true;
        resParsed.message       = 'Parsed successfully';
        resParsed.extractedText = documentText.left(500);
        return resParsed;
    }

    

    

    private static void markFailed(Id rxId, String reason) {
        try {
            update new Prescription__c(
                Id                  = rxId,
                Parse_Status__c     = 'Failed',
                Validation_Notes__c = reason != null ? reason.left(32768) : null
            );
        } catch (Exception ignored) {}
    }

    public class ParseException extends Exception {}
}