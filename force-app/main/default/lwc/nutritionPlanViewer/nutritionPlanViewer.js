import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent }      from 'lightning/platformShowToastEvent';
import { NavigationMixin }     from 'lightning/navigation';
import getActiveNutritionPlan  from '@salesforce/apex/NutritionPlanController.getActivePlan';
import regeneratePlan          from '@salesforce/apex/NutritionPlanController.regeneratePlan';
import getCurrentPatientId from '@salesforce/apex/CommunityPatientContext.getCurrentPatientId';

const DAYS = [
    { key: 'monday',    label: 'Mon' },
    { key: 'tuesday',   label: 'Tue' },
    { key: 'wednesday', label: 'Wed' },
    { key: 'thursday',  label: 'Thu' },
    { key: 'friday',    label: 'Fri' },
    { key: 'saturday',  label: 'Sat' },
    { key: 'sunday',    label: 'Sun' }
];

export default class NutritionPlanViewer
        extends NavigationMixin(LightningElement) {

    @api patientId;
    @api recordId;

    @track plan           = null;
    @track isLoading      = true;
    @track selectedDay    = 'monday';
    @track parsedMealPlan = {};

    connectedCallback(){
        this.patientId = this.recordId;
    }

    // ── Wire ─────────────────────────────────────────────────────────────────

    @wire(getActiveNutritionPlan, { patientId: '$patientId' })
    wiredPlan({ error, data }) {
        this.isLoading = false;
        if (data) {
            this.plan = data;
            this.parseMealPlan(data.Weekly_Meal_Plan__c);
        } else if (error) {
            const msg = this.extractErrorMessage(error);
            this.dispatchEvent(new ShowToastEvent({
                title   : 'Could not load nutrition plan',
                message : msg,
                variant : 'error'
            }));
        }
    }

    // ── Core state getters ────────────────────────────────────────────────────

    // hasPlan gates ALL plan property access in the template.
    // The template header and all {plan.XXX} bindings are inside
    // <template if:true={hasPlan}> so they never run when plan is null.
    get hasPlan()   { return !this.isLoading && this.plan !== null; }
    get hasNoPlan() { return !this.isLoading && this.plan === null; }

    // ── Header getters (only called when hasPlan is true) ─────────────────────

    get formattedDate() {
        if (!this.plan || !this.plan.Generated_Date__c) return '';
        try {
            return new Date(this.plan.Generated_Date__c)
                .toLocaleDateString('en-CA', {
                    year: 'numeric', month: 'short', day: 'numeric'
                });
        } catch (e) {
            return this.plan.Generated_Date__c;
        }
    }

    get statusClass() {
        const s = this.plan && this.plan.Status__c
            ? this.plan.Status__c : 'active';
        return 'status-badge status-'
               + s.toLowerCase().replace(/\s+/g, '-');
    }

    get hasPrecautions() {
        return this.plan
            && this.plan.Precautions__c
            && this.plan.Precautions__c.trim().length > 0;
    }

    get precautionsList() {
        if (!this.plan || !this.plan.Precautions__c) return [];
        return this.plan.Precautions__c
            .split('\n')
            .map(s => s.trim())
            .filter(s => s.length > 0);
    }

    // ── Day tab getters ───────────────────────────────────────────────────────

    get days() {
        return DAYS.map(d => ({
            ...d,
            isActive : d.key === this.selectedDay,
            tabClass : 'day-tab'
                       + (d.key === this.selectedDay ? ' day-tab--active' : '')
        }));
    }

    get selectedDayMeals() {
        if (!this.parsedMealPlan) return null;
        const dayData = this.parsedMealPlan[this.selectedDay];
        if (!dayData) return null;

        // If the day's value is already an array of meals, return it
        if (Array.isArray(dayData)) return dayData;

        // If it is an object with meal-time keys (breakfast, lunch, etc.)
        if (typeof dayData === 'object') {
            return Object.entries(dayData).map(([time, details]) => {
                if (typeof details === 'string') {
                    return {
                        time        : this.capitalise(time),
                        name        : details,
                        description : '',
                        calories    : '—',
                        protein     : '—'
                    };
                }
                return {
                    time        : this.capitalise(time),
                    name        : details.name        || '',
                    description : details.description || '',
                    calories    : details.calories    || '—',
                    protein     : details.protein     || '—'
                };
            });
        }

        // String fallback
        if (typeof dayData === 'string') {
            return [{ time: 'All day', name: dayData,
                      description: '', calories: '—', protein: '—' }];
        }
        return null;
    }

    // ── Foods getters ─────────────────────────────────────────────────────────

    get foodsToAvoidList() {
        if (!this.plan || !this.plan.Foods_to_Avoid__c) return null;
        return this.plan.Foods_to_Avoid__c
            .split(/[,\n]/)
            .map(s => s.trim())
            .filter(s => s.length > 0);
    }

    get recommendedFoodsList() {
        if (!this.plan || !this.plan.Recommended_Foods__c) return [];
        return this.plan.Recommended_Foods__c
            .split(/[,\n]/)
            .map(s => s.trim())
            .filter(s => s.length > 0);
    }

    // ── Event handlers ────────────────────────────────────────────────────────

    handleDaySelect(event) {
        this.selectedDay = event.currentTarget.dataset.day;
    }

    async handleRegenerate() {
        this.isLoading = true;
        try {
            await regeneratePlan({ patientId: this.patientId });
            this.dispatchEvent(new ShowToastEvent({
                title   : 'Regenerating',
                message : 'Your new nutrition plan is being created. '
                          + 'Refresh in a moment.',
                variant : 'info'
            }));
        } catch (e) {
            this.dispatchEvent(new ShowToastEvent({
                title   : 'Error',
                message : this.extractErrorMessage(e),
                variant : 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    handleDownload() {
        if (!this.plan) return;
        const content = this.buildDownloadText();
        const blob    = new Blob([content], { type: 'text/plain' });
        const url     = URL.createObjectURL(blob);
        const a       = document.createElement('a');
        a.href        = url;
        a.download    = 'NutritionPlan.txt';
        a.click();
        URL.revokeObjectURL(url);
    }

    // ── Private helpers ───────────────────────────────────────────────────────

    parseMealPlan(jsonStr) {
        if (!jsonStr) {
            this.parsedMealPlan = {};
            return;
        }
        try {
            const parsed = JSON.parse(jsonStr);
            this.parsedMealPlan = (parsed && typeof parsed === 'object'
                && !Array.isArray(parsed)) ? parsed : {};
        } catch (e) {
            // If it is plain text, show it under Monday
            this.parsedMealPlan = {
                monday: jsonStr
            };
        }
    }

    buildDownloadText() {
        if (!this.plan) return '';
        return [
            'NUTRITION PLAN: ' + (this.plan.Plan_Name__c || ''),
            'Generated: '      + this.formattedDate,
            'Daily Calories: ' + (this.plan.Daily_Calories__c || '—') + ' kcal',
            'Protein: '        + (this.plan.Protein_Target_g__c || '—')
                + 'g  |  Carbs: ' + (this.plan.Carb_Target_g__c || '—')
                + 'g  |  Fat: '   + (this.plan.Fat_Target_g__c  || '—') + 'g',
            '',
            'FOODS TO AVOID:',
            this.plan.Foods_to_Avoid__c || 'None specified',
            '',
            'RECOMMENDED FOODS:',
            this.plan.Recommended_Foods__c || 'None specified',
            '',
            'WEEKLY MEAL PLAN:',
            this.plan.Weekly_Meal_Plan__c || '',
            '',
            'PRECAUTIONS:',
            this.plan.Precautions__c || 'None'
        ].join('\n');
    }

    capitalise(str) {
        if (!str || typeof str !== 'string') return str;
        return str.charAt(0).toUpperCase() + str.slice(1);
    }

    /**
     * Safely extract a human-readable string from any error shape.
     * Wire errors and Apex errors are objects — never bind them directly.
     */
    extractErrorMessage(error) {
        if (!error) return 'An unknown error occurred.';
        if (typeof error === 'string') return error;
        if (error.body) {
            if (typeof error.body.message === 'string') return error.body.message;
            if (Array.isArray(error.body.pageErrors)
                    && error.body.pageErrors.length > 0) {
                return error.body.pageErrors[0].message || 'Page error.';
            }
        }
        if (error.message && typeof error.message === 'string') {
            return error.message;
        }
        try { return JSON.stringify(error); }
        catch (e) { return 'Could not load nutrition plan.'; }
    }
}