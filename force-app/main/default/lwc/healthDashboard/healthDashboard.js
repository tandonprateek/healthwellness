// healthDashboard.js
import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import getPatientSummary from '@salesforce/apex/PatientDashboardController.getPatientSummary';

import PATIENT_FIRST_NAME   from '@salesforce/schema/Patient_Profile__c.First_Name__c';
import PATIENT_LAST_NAME    from '@salesforce/schema/Patient_Profile__c.Last_Name__c';
import PATIENT_BMI          from '@salesforce/schema/Patient_Profile__c.BMI__c';
import PATIENT_ACTIVITY     from '@salesforce/schema/Patient_Profile__c.Activity_Level__c';
import PATIENT_BLOOD        from '@salesforce/schema/Patient_Profile__c.Blood_Type__c';
import PATIENT_CONSENT      from '@salesforce/schema/Patient_Profile__c.AI_Consent__c';
import getCurrentPatientId from
  '@salesforce/apex/CommunityPatientContext.getCurrentPatientId';

export default class HealthDashboard extends LightningElement {

    @api patientId;
    @api defaultTab = 'upload';

    @track activeTab  = this.defaultTab || 'upload';
    @track summary    = null;
    @track showAgentChat = true;

    connectedCallback() {
        getCurrentPatientId().then(id => {
            this.patientId = id;
        });
    }

    @wire(getRecord, {
        recordId: '$patientId',
        fields: [PATIENT_FIRST_NAME, PATIENT_LAST_NAME, PATIENT_BMI,
                 PATIENT_ACTIVITY, PATIENT_BLOOD, PATIENT_CONSENT]
    })
    patient;

    @wire(getPatientSummary, { patientId: '$patientId' })
    wiredSummary({ data }) { if (data) this.summary = data; }

    // ── Getters ──────────────────────────────────────────────────────────────

    get patientName() {
        const f = getFieldValue(this.patient.data, PATIENT_FIRST_NAME) || '';
        const l = getFieldValue(this.patient.data, PATIENT_LAST_NAME)  || '';
        return `${f} ${l}`.trim() || 'Patient';
    }
    get bmi()           { return getFieldValue(this.patient.data, PATIENT_BMI)      || '—'; }
    get activityLevel() { return getFieldValue(this.patient.data, PATIENT_ACTIVITY) || '—'; }
    get bloodType()     { return getFieldValue(this.patient.data, PATIENT_BLOOD)    || '—'; }
    get hasConsent()    { return getFieldValue(this.patient.data, PATIENT_CONSENT)  ?? true; }

    get activeConditionsLabel() {
        const n = this.summary?.activeConditions ?? 0;
        return `${n} Active Condition${n !== 1 ? 's' : ''}`;
    }
    get activeMedsLabel() {
        const n = this.summary?.activeMedications ?? 0;
        return `${n} Medication${n !== 1 ? 's' : ''}`;
    }

    get hasActivePrescription() { return !!this.summary?.latestPrescription; }
    get rxDate()   { return this.summary?.latestPrescription?.Upload_Date__c   || ''; }
    get rxDoctor() { return this.summary?.latestPrescription?.Prescribing_Doctor__c || 'Unknown doctor'; }

    // ── Tab helpers ───────────────────────────────────────────────────────────

    isTab(name) { return this.activeTab === name; }

    // Class helper used by template-specific getters below
    tab(name) {
        return 'dash-tab' + (this.activeTab === name ? ' dash-tab--active' : '');
    }

    // Template-friendly boolean getters (avoid calling functions from template)
    get isUploadTab()    { return this.activeTab === 'upload'; }
    get isNutritionTab() { return this.activeTab === 'nutrition'; }
    get isFitnessTab()   { return this.activeTab === 'fitness'; }
    get isSymptomsTab()  { return this.activeTab === 'symptoms'; }
    get isHistoryTab()   { return this.activeTab === 'history'; }

    // Template-friendly class getters for tab buttons
    get tabUpload()     { return this.tab('upload'); }
    get tabNutrition()  { return this.tab('nutrition'); }
    get tabFitness()    { return this.tab('fitness'); }
    get tabSymptoms()   { return this.tab('symptoms'); }
    get tabHistory()    { return this.tab('history'); }

    handleTabChange(event) {
        this.activeTab = event.currentTarget.dataset.tab;
    }

    // ── Events ────────────────────────────────────────────────────────────────

    handleParseComplete() {
        this.dispatchEvent(new ShowToastEvent({
            title:   '✅ Prescription Processed',
            message: 'Your plans are being generated. Switch to Nutrition or Fitness tabs shortly.',
            variant: 'success',
            mode:    'sticky'
        }));
        // Auto-navigate to Nutrition tab after 3s
        setTimeout(() => { this.activeTab = 'nutrition'; }, 3000);
    }

    handleViewPrescription() {
        // Navigate to Prescription__c record
    }

    toggleChat() {
        // Agentforce embedded chat: open/close
        const chatEl = this.template.querySelector('lightning-service-cloud-voice-toolbar');
        if (chatEl) chatEl.toggle();
    }
}