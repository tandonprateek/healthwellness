import { LightningElement, api, track, wire } from 'lwc';
import getHealthHistory   from '@salesforce/apex/HealthHistoryController.getHistory';
import getPrecautions     from '@salesforce/apex/HealthHistoryController.getPrecautions';
import getCurrentPatientId from
  '@salesforce/apex/CommunityPatientContext.getCurrentPatientId';
  
const EVENT_COLORS = {
    'Condition Diagnosed'  : 'red',
    'Condition Reactivated': 'orange',
    'Prescription Uploaded': 'blue',
    'Plan Generated'       : 'green',
    'Symptom Check'        : 'yellow',
    'Plan Archived'        : 'gray',
    'Error'                : 'red'
};

const PREC_CATEGORY_COLORS = {
    'Nutrition': 'green', 'Fitness': 'blue',
    'Medication': 'orange', 'Symptom': 'red'
};

const PAGE_SIZE = 10;

export default class HealthHistoryTimeline extends LightningElement {

    @api patientId;

    @track history       = [];
    @track precautions   = [];
    @track isLoading     = true;
    @track filterType    = '';
    @track pageSize      = PAGE_SIZE;

    connectedCallback() {
        getCurrentPatientId().then(id => {
            this.patientId = id;
        });
    }

    @wire(getHealthHistory, { patientId: '$patientId', pageSize: '$pageSize' })
    wiredHistory({ error, data }) {
        this.isLoading = false;
        if (data) {
            this.history = data.map(h => ({
                ...h,
                formattedDate: this.formatDate(h.Event_Date__c),
                dotClass: 'tl-dot tl-dot--' + (EVENT_COLORS[h.Event_Type__c] || 'gray')
            }));
        }
    }

    @wire(getPrecautions, { patientId: '$patientId' })
    wiredPrecautions({ data }) {
        if (data) {
            try {
                const parsed = JSON.parse(data);
                this.precautions = (parsed.criticalPrecautions || []).map(p => ({
                    ...p,
                    cardClass: 'prec-card prec-card--' + (PREC_CATEGORY_COLORS[p.category] || 'gray')
                }));
            } catch (e) { /* silent */ }
        }
    }

    get filterOptions() {
        return [
            { label: 'All Events',          value: '' },
            { label: 'Conditions',           value: 'Condition Diagnosed' },
            { label: 'Prescriptions',        value: 'Prescription Uploaded' },
            { label: 'Plans',               value: 'Plan Generated' },
            { label: 'Symptom Checks',       value: 'Symptom Check' }
        ];
    }

    get filteredHistory() {
        if (!this.filterType) return this.history;
        return this.history.filter(h => h.Event_Type__c === this.filterType);
    }

    get hasPrecautions() { return this.precautions?.length > 0; }
    get isEmpty()        { return !this.isLoading && this.filteredHistory.length === 0; }
    get hasMore()        { return this.history.length >= this.pageSize; }

    handleFilterChange(event) { this.filterType = event.detail.value; }
    handleLoadMore()           { this.pageSize  += PAGE_SIZE; }

    formatDate(dateStr) {
        if (!dateStr) return '';
        return new Date(dateStr).toLocaleDateString('en-CA', {
            year: 'numeric', month: 'short', day: 'numeric'
        });
    }
}