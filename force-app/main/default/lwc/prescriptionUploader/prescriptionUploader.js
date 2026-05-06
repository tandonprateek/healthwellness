import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent }  from 'lightning/platformShowToastEvent';
import { wire as wireDecorator } from 'lwc';
import uploadAndLink       from '@salesforce/apex/FileUploadController.uploadAndLink';
import pollStatus          from '@salesforce/apex/FileUploadController.pollStatus';
import getPreviousPrescriptions
                           from '@salesforce/apex/FileUploadController.getPreviousPrescriptions';
import getPatientConsent   from '@salesforce/apex/FileUploadController.getPatientConsent';
import getParsedSummary from '@salesforce/apex/FileUploadController.getParsedSummary';
import getExtractedMedicines from '@salesforce/apex/FileUploadController.getExtractedMedicines';
import getExtractedConditions from '@salesforce/apex/FileUploadController.getExtractedConditions';
import getPrescriptionHeader from '@salesforce/apex/FileUploadController.getPrescriptionHeader';
import getCurrentPatientId from
  '@salesforce/apex/CommunityPatientContext.getCurrentPatientId';
  
// ── Constants ────────────────────────────────────────────────────────────────
const POLL_INTERVAL_MS  = 3000;   // poll every 3 s
const UPLOAD_TIMEOUT_MS = 120000; // 2 min max parse wait
const MAX_FILE_BYTES    = 5 * 1024 * 1024; // 5 MB

const PARSE_STEPS = [
    { label: 'File received',           key: 'received'  },
    { label: 'Extracting text content', key: 'extracting' },
    { label: 'AI analysing medications',key: 'analysing'  },
    { label: 'Building health records', key: 'building'   },
    { label: 'Plans queued',            key: 'queued'     }
];

// ─────────────────────────────────────────────────────────────────────────────
export default class PrescriptionUploader extends LightningElement {

    // ── Public API ────────────────────────────────────────────────────────────
    @api patientId;
    @api recordId;

    // ── Tracked state ─────────────────────────────────────────────────────────
    @track uploadState          = 'idle';   // idle|uploading|parsing|complete|error
    @track selectedFileName     = '';
    @track uploadProgress       = 0;
    @track errorMessage         = '';
    @track prescriptionId       = null;
    @track currentParseStep     = 0;        // 0-4 index into PARSE_STEPS
    @track extractedMedicines   = [];
    @track extractedConditions  = [];
    @track prescribingDoctor    = '';
    @track prescriptionDate     = '';
    @track isDragOver           = false;
    @track hasConsent           = true;
    @track previousPrescriptions= [];

    // ── Private ───────────────────────────────────────────────────────────────
    _pollingInterval  = null;
    _uploadTimeout    = null;
    _stepInterval     = null;
    _selectedFileBlob = null; // held for manual drag-drop path

    // ─────────────────────────────────────────────────────────────────────────
    // LIFECYCLE
    // ─────────────────────────────────────────────────────────────────────────

    connectedCallback() {
        //getCurrentPatientId().then(id => {
            this.patientId = this.recordId;
            this._loadConsent();
        this._loadPreviousPrescriptions();
       // });
        
        
    }

    disconnectedCallback() {
        this._clearTimers();
    }

    // ─────────────────────────────────────────────────────────────────────────
    // WIRE / DATA LOADING
    // ─────────────────────────────────────────────────────────────────────────

     _loadConsent() {
        try {
            this.hasConsent =  getPatientConsent({ patientId: this.patientId });
        } catch (e) {
            this.hasConsent = true; // fail-open; server will enforce
        }
    }

     _loadPreviousPrescriptions() {
        try {
            const rxList =  getPreviousPrescriptions({ patientId: this.patientId });
            this.previousPrescriptions = (rxList || []).map(rx => ({
                ...rx,
                fileIcon      : rx.File_Type__c === 'PDF' ? '📄' : '📊',
                formattedDate : rx.Upload_Date__c
                    ? new Date(rx.Upload_Date__c).toLocaleDateString('en-CA',
                        { year:'numeric', month:'short', day:'numeric' })
                    : '',
                statusClass   : 'prev-status prev-status--'
                    + (rx.Parse_Status__c || 'pending').toLowerCase().replace(' ', '-')
            }));
        } catch (e) { /* silent — list is optional */ }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // GETTERS
    // ─────────────────────────────────────────────────────────────────────────

    get acceptedFormats()  { return ['.pdf', '.xlsx', '.xls']; }

    get isIdle()           { return this.uploadState === 'idle'; }
    get isUploading()      { return this.uploadState === 'uploading'; }
    get isParsing()        { return this.uploadState === 'parsing'; }
    get isComplete()       { return this.uploadState === 'complete'; }
    get isError()          { return this.uploadState === 'error'; }

    get dropZoneClass() {
        return 'drop-zone' + (this.isDragOver ? ' drop-zone--active' : '');
    }

    get uploadProgressStyle() {
        return `width: ${this.uploadProgress}%`;
    }

    get hasPreviousPrescriptions() {
        return this.previousPrescriptions && this.previousPrescriptions.length > 0;
    }

    get extractedMedicineCount() { return this.extractedMedicines.length; }
    get extractedConditionCount() { return this.extractedConditions.length; }
    get hasExtractedMedicines()  { return this.extractedMedicines.length > 0; }
    get hasExtractedConditions() { return this.extractedConditions.length > 0; }

    /** Animated parse step indicators */
    get parseSteps() {
        return PARSE_STEPS.map((step, index) => {
            let indicator, cls;
            if (index < this.currentParseStep) {
                indicator = '✅'; cls = 'parse-step parse-step--done';
            } else if (index === this.currentParseStep) {
                indicator = '⏳'; cls = 'parse-step parse-step--active';
            } else {
                indicator = '○'; cls = 'parse-step parse-step--pending';
            }
            return { label: step.label, key: step.key, indicator, stepClass: cls };
        });
    }

    // ─────────────────────────────────────────────────────────────────────────
    // DRAG & DROP HANDLERS
    // ─────────────────────────────────────────────────────────────────────────

    handleDragOver(event) {
        event.preventDefault();
        event.stopPropagation();
        this.isDragOver = true;
    }

    handleDragLeave(event) {
        event.preventDefault();
        this.isDragOver = false;
    }

    handleDrop(event) {
        event.preventDefault();
        event.stopPropagation();
        this.isDragOver = false;
        const files = event.dataTransfer?.files;
        if (files && files.length > 0) {
            this._processNativeFile(files[0]);
        }
    }

    handleZoneClick(event) {
        // Prevent double-firing when the label/input is clicked directly
        if (event.target.tagName === 'LABEL' || event.target.tagName === 'INPUT') return;
        this.template.querySelector('#fileInput')?.click();
    }

    handleFileInputChange(event) {
        const files = event.target.files;
        if (files && files.length > 0) {
            this._processNativeFile(files[0]);
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // SALESFORCE NATIVE LIGHTNING-FILE-UPLOAD HANDLER
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Called by lightning-file-upload after it successfully uploads the file
     * to Salesforce ContentVersion. We receive the ContentDocumentId and
     * pass it to FileUploadController.uploadAndLink().
     */
    async handleSalesforceUpload(event) {
        const uploadedFiles = event.detail.files;
        if (!uploadedFiles || uploadedFiles.length === 0) return;

        const file = uploadedFiles[0];
        this.selectedFileName = file.name;
        this.uploadState      = 'uploading';
        this._simulateUploadProgress();

        try {
            const rxId = await uploadAndLink({
                patientId        : this.patientId,
                fileName         : file.name,
                fileType         : this._detectFileType(file.name),
                contentDocumentId: file.documentId
            });
            this.prescriptionId = rxId;
            this.uploadState    = 'parsing';
            this.currentParseStep = 0;
            this._startPolling();
            this._animateParseSteps();
        } catch (e) {
            this._setError(e.body?.message || e.message || 'Upload failed');
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // DRAG-DROP NATIVE FILE PATH
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * For drag-drop or native <input> files, we first need to upload the file
     * bytes to Salesforce as a ContentVersion via a base64 Apex method,
     * then proceed exactly as the lightning-file-upload path.
     */
    async _processNativeFile(file) {
        if (!this._validateFile(file)) return;

        this.selectedFileName = file.name;
        this._selectedFileBlob = file;
        this.uploadState   = 'uploading';
        this.uploadProgress = 0;
        this._simulateUploadProgress();

        try {
            const base64 = await this._readFileAsBase64(file);
            const rxId   = await uploadAndLink({
                patientId        : this.patientId,
                fileName         : file.name,
                fileType         : this._detectFileType(file.name),
                contentDocumentId: null,       // signals base64 path to Apex
                fileBase64       : base64       // raw base64 data
            });
            this.prescriptionId = rxId;
            this.uploadState    = 'parsing';
            this.currentParseStep = 0;
            this._startPolling();
            this._animateParseSteps();
        } catch (e) {
            this._setError(e.body?.message || e.message || 'Upload failed');
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // POLLING
    // ─────────────────────────────────────────────────────────────────────────

    _startPolling() {
        this._clearTimers();

        // Safety timeout — if parsing takes > 2 min something went wrong
        this._uploadTimeout = setTimeout(() => {
            this._clearTimers();
            this._setError('Parsing timed out. Please try uploading the file again.');
        }, UPLOAD_TIMEOUT_MS);

        this._pollingInterval = setInterval(async () => {
            try {
                const status = await pollStatus({ prescriptionId: this.prescriptionId });

                if (status === 'Parsed') {
                    this._clearTimers();
                    this.currentParseStep = PARSE_STEPS.length; // all steps done
                    await this._loadExtractedData();
                    this.uploadState = 'complete';
                    this._fireParseComplete();
                    this._loadPreviousPrescriptions(); // refresh list

                } else if (status === 'Failed') {
                    this._clearTimers();
                    this._setError(
                        'AI could not extract data from this file. '
                        + 'Please ensure the prescription is clearly legible and try again.');
                }
                // 'Pending' or 'Parsing' → keep polling

            } catch (e) {
                this._clearTimers();
                this._setError('Lost connection while checking parse status. Please refresh.');
            }
        }, POLL_INTERVAL_MS);
    }

    /** Animate parse step indicators every 6 s to show progress to the user */
    _animateParseSteps() {
        this._stepInterval = setInterval(() => {
            if (this.currentParseStep < PARSE_STEPS.length - 1) {
                this.currentParseStep++;
            }
        }, 6000);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // POST-PARSE: LOAD EXTRACTED DATA FOR PREVIEW
    // ─────────────────────────────────────────────────────────────────────────

    async _loadExtractedData() {
    try {
        const rx = await getParsedSummary({ prescriptionId: this.prescriptionId });

        if (rx) {
            this.prescribingDoctor  = rx.prescribingDoctor || '';
            this.prescriptionDate   = rx.prescriptionDate  || '';
            this.extractedMedicines = [...rx.medicines] || [];
            this.extractedConditions= [...rx.conditions] || [];
        } else {
            // Fallback — load directly from Salesforce records
            await this._loadExtractedFromRecords();
        }
    } catch (e) {
        await this._loadExtractedFromRecords();
    }
}

    async _loadExtractedFromRecords() {
        try {
            const [meds, conds, rxHeader] = await Promise.all([
                getExtractedMedicines({ prescriptionId: this.prescriptionId }),
                getExtractedConditions({ prescriptionId: this.prescriptionId }),
                getPrescriptionHeader({ prescriptionId: this.prescriptionId })
            ]);

            this.extractedMedicines = meds || [];
            this.extractedConditions = conds || [];
            // use rxHeader to set header fields as needed
        } catch (e) {
            this._setError('Failed to load extracted data.');
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // ACTION HANDLERS
    // ─────────────────────────────────────────────────────────────────────────

    handleReset() {
        this._clearTimers();
        this.uploadState       = 'idle';
        this.uploadProgress    = 0;
        this.selectedFileName  = '';
        this.errorMessage      = '';
        this.prescriptionId    = null;
        this.currentParseStep  = 0;
        this.extractedMedicines   = [];
        this.extractedConditions  = [];
        this.prescribingDoctor    = '';
        this.prescriptionDate     = '';
        this._selectedFileBlob    = null;

        // Reset file input value so same file can be re-uploaded
        const fileInput = this.template.querySelector('#fileInput');
        if (fileInput) fileInput.value = '';
    }

    handleViewPlans() {
        // Tell the parent dashboard to navigate to the nutrition tab
        this.dispatchEvent(new CustomEvent('viewplans', {
            bubbles: true, composed: true
        }));
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PRIVATE UTILITIES
    // ─────────────────────────────────────────────────────────────────────────

    _validateFile(file) {
        const ext   = file.name.split('.').pop().toLowerCase();
        const valid = ['pdf', 'xlsx', 'xls'];
        if (!valid.includes(ext)) {
            this._showToast(
                'Invalid file type',
                'Please upload a PDF or Excel file (.pdf, .xlsx, .xls)',
                'error'
            );
            return false;
        }
        if (file.size > MAX_FILE_BYTES) {
            this._showToast(
                'File too large',
                'Maximum file size is 5 MB. Please compress the file and try again.',
                'error'
            );
            return false;
        }
        return true;
    }

    _detectFileType(fileName) {
        const ext = (fileName || '').split('.').pop().toLowerCase();
        return ext === 'pdf' ? 'PDF' : 'Excel';
    }

    _readFileAsBase64(file) {
        return new Promise((resolve, reject) => {
            const reader = new FileReader();
            reader.onload  = () => resolve(reader.result.split(',')[1]); // strip data: prefix
            reader.onerror = () => reject(new Error('File read failed'));
            reader.readAsDataURL(file);
        });
    }

    /** Fake incremental upload progress for visual feedback */
    _simulateUploadProgress() {
        this.uploadProgress = 0;
        const timer = setInterval(() => {
            if (this.uploadProgress < 90) {
                this.uploadProgress = Math.min(this.uploadProgress + 15, 90);
            } else {
                clearInterval(timer);
            }
        }, 300);
    }

    _setError(msg) {
        this._clearTimers();
        this.errorMessage = msg;
        this.uploadState  = 'error';
        this._showToast('Upload Failed', msg, 'error');
    }

    _fireParseComplete() {
        this.dispatchEvent(new CustomEvent('parsecomplete', {
            detail: {
                prescriptionId   : this.prescriptionId,
                medicineCount    : this.extractedMedicines.length,
                conditionCount   : this.extractedConditions.length
            },
            bubbles  : true,
            composed : true
        }));
        this._showToast(
            '✅ Prescription Analysed',
            `Found ${this.extractedMedicines.length} medication(s). Plans are being generated.`,
            'success'
        );
    }

    _clearTimers() {
        if (this._pollingInterval)  clearInterval(this._pollingInterval);
        if (this._stepInterval)     clearInterval(this._stepInterval);
        if (this._uploadTimeout)    clearTimeout(this._uploadTimeout);
        this._pollingInterval = null;
        this._stepInterval    = null;
        this._uploadTimeout   = null;
    }

    _showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}