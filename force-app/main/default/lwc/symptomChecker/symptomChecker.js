import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import analyseSymptoms  from '@salesforce/apex/SymptomCheckController.analyseSymptoms';
import saveSymptomCheck from '@salesforce/apex/SymptomCheckController.saveSymptomCheck';

const DURATION_OPTIONS = [
    { label: 'Less than a day',   value: 'Less than a day' },
    { label: '1–2 days',          value: '1-2 days' },
    { label: '3–7 days',          value: '3-7 days' },
    { label: '1–2 weeks',         value: '1-2 weeks' },
    { label: 'More than 2 weeks', value: 'More than 2 weeks' }
];

const QUICK_SYMPTOMS = [
    'Headache', 'Nausea', 'Dizziness', 'Fatigue',
    'Chest pain', 'Shortness of breath', 'Fever', 'Joint pain'
];

const SEVERITY_ICONS = {
    Mild:      '🟢',
    Moderate:  '🟡',
    Severe:    '🟠',
    Emergency: '🔴'
};

export default class SymptomChecker extends LightningElement {

    @api patientId;
    @api recordId;;

    @track symptoms    = '';
    @track duration    = '';
    @track isAnalysing = false;
    @track isSaving    = false;
    @track result      = null;     // now holds typed SymptomResult from Apex
    @track errorMsg    = '';


    connectedCallback(){
        this.parentId = this.recordId;
    }
    // ── Getters ──────────────────────────────────────────────────────────────

    get durationOptions() { return DURATION_OPTIONS; }
    get quickSymptoms()   { return QUICK_SYMPTOMS; }
    get hasResult()       { return this.result !== null && this.result.success; }
    get hasError()        { return !!this.errorMsg; }

    // Red flags come back as a newline-separated string from Apex
    get redFlagsList() {
        if (!this.result?.redFlags) return [];
        return this.result.redFlags
            .split('\n')
            .map(s => s.trim())
            .filter(s => s.length > 0);
    }
    get hasRedFlags()  { return this.redFlagsList.length > 0; }

    // Assessment may contain self-care advice appended with \n\n
    get assessmentText() {
        return this.result?.assessment || '';
    }

    get severityIcon() {
        return SEVERITY_ICONS[this.result?.severityLevel] || '🔵';
    }

    get severityCardClass() {
        const level = (this.result?.severityLevel || 'mild').toLowerCase();
        return `severity-card severity-card--${level}`;
    }

    get isSideEffect() {
        return this.result?.isMedicationSideEffect === true;
    }

    get relatedMedicine() {
        return this.result?.relatedMedicationName || '';
    }

    get recommendedAction() {
        return this.result?.recommendedAction || 'See Doctor';
    }

    get urgencyReason() {
        const level = this.result?.severityLevel;
        if (level === 'Emergency') return 'Call emergency services (911) immediately.';
        if (level === 'Severe')    return 'Contact your doctor today or go to urgent care.';
        if (level === 'Moderate')  return 'Book an appointment with your doctor soon.';
        return 'Monitor symptoms. See a doctor if they worsen.';
    }

    // ── Handlers ─────────────────────────────────────────────────────────────

    handleSymptomsChange(event) { this.symptoms = event.target.value; }
    handleDurationChange(event) { this.duration  = event.detail.value; }

    handleQuickSymptom(event) {
        const chip = event.currentTarget.dataset.symptom;
        this.symptoms = this.symptoms
            ? this.symptoms + ', ' + chip
            : chip;
    }

    async handleAnalyse() {
        if (!this.symptoms.trim()) {
            this.showToast('Please describe your symptoms first.', 'warning');
            return;
        }
        this.isAnalysing = true;
        this.result      = null;
        this.errorMsg    = '';

        try {
            // analyseSymptoms now returns a typed SymptomResult object.
            // The Apex controller does: callout FIRST, then DML —
            // so the "uncommitted work pending" error cannot occur.
            const res = await analyseSymptoms({
                patientId : this.patientId,
                symptoms  : this.symptoms,
                duration  : this.duration || 'Not specified'
            });

            if (res && res.success) {
                this.result   = res;
                this.errorMsg = '';
            } else {
                this.errorMsg = res?.errorMessage || 'Analysis returned no result.';
                this.showToast(this.errorMsg, 'error');
            }

        } catch (e) {
            // e.body.message contains the AuraHandledException message from Apex
            const msg = e?.body?.message || e?.message || 'Unknown error';
            this.errorMsg = msg;
            this.showToast('Analysis failed: ' + msg, 'error');
        } finally {
            this.isAnalysing = false;
        }
    }

    async handleSave() {
        if (!this.result?.symptomCheckId) return;
        this.isSaving = true;
        try {
            await saveSymptomCheck({
                patientId   : this.patientId,
                symptoms    : this.symptoms,
                duration    : this.duration,
                aiAssessment: this.result.rawJson,
                severity    : this.result.severityLevel
            });
            this.showToast(
                'Symptom check saved to your health history.', 'success');
        } catch (e) {
            this.showToast('Save failed: ' + (e?.body?.message || ''), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    handleReset() {
        this.result    = null;
        this.symptoms  = '';
        this.duration  = '';
        this.errorMsg  = '';
    }

    // ── Private ───────────────────────────────────────────────────────────────

    showToast(message, variant) {
        this.dispatchEvent(new ShowToastEvent({
            title  : variant === 'error' ? 'Error'
                   : variant === 'success' ? 'Success' : 'Notice',
            message,
            variant
        }));
    }
}