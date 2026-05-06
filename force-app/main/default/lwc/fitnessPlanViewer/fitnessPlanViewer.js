import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent }    from 'lightning/platformShowToastEvent';
import getActiveFitnessPlan  from '@salesforce/apex/FitnessPlanController.getActivePlan';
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

const EXERCISE_ICONS = {
    cardio     : '🏃',
    strength   : '💪',
    yoga       : '🧘',
    swimming   : '🏊',
    cycling    : '🚴',
    walking    : '🚶',
    stretching : '🤸',
    rest       : '😴'
};

export default class FitnessPlanViewer extends LightningElement {

    @api patientId;
    @api recordId;

    @track plan           = null;
    @track isLoading      = true;
    @track selectedDay    = 'monday';
    @track parsedSchedule = {};

    connectedCallback(){
        this.patientId = this.recordId;
    }

    // ── Wire ─────────────────────────────────────────────────────────────────

    @wire(getActiveFitnessPlan, { patientId: '$patientId' })
    wiredPlan({ error, data }) {
        this.isLoading = false;
        if (data) {
            this.plan = data;
            this.parseSchedule(data.Weekly_Schedule__c);
        } else if (error) {
            // Safely extract a string message from the error object
            // error is a JS object — never bind it directly to the template
            const msg = this.extractErrorMessage(error);
            this.dispatchEvent(new ShowToastEvent({
                title   : 'Could not load fitness plan',
                message : msg,
                variant : 'error'
            }));
        }
    }

    // ── Core state getters ────────────────────────────────────────────────────

    // hasPlan guards ALL plan property access in the template
    get hasPlan()   { return !this.isLoading && this.plan !== null; }
    get hasNoPlan() { return !this.isLoading && this.plan === null; }

    // ── Day tab getters ───────────────────────────────────────────────────────

    get days() {
        return DAYS.map(d => ({
            ...d,
            isActive : d.key === this.selectedDay,
            tabClass : 'day-tab'
                       + (d.key === this.selectedDay ? ' day-tab--active' : '')
        }));
    }

    // ── Workout panel getters ─────────────────────────────────────────────────

    get selectedDayWorkout() {
        if (!this.parsedSchedule) {
            return { focus: 'Rest Day 😴', exercises: [] };
        }
        const raw = this.parsedSchedule[this.selectedDay];
        if (!raw) {
            return { focus: 'Rest Day 😴', exercises: [] };
        }
        if (typeof raw === 'string') {
            return { focus: raw, exercises: [] };
        }
        const exercises = Array.isArray(raw.exercises) ? raw.exercises : [];
        return {
            focus     : raw.focus || '',
            exercises : exercises
        };
    }

    // Used by the template to guard the for:each loop
    get hasExercises() {
        return this.selectedDayWorkout
            && Array.isArray(this.selectedDayWorkout.exercises)
            && this.selectedDayWorkout.exercises.length > 0;
    }

    get exercisesToAvoidList() {
        // plan is null-safe because this getter is only called inside hasPlan
        if (!this.plan || !this.plan.Exercises_to_Avoid__c) return null;
        return this.plan.Exercises_to_Avoid__c
            .split(/[\n,]/)
            .map(s => s.trim())
            .filter(s => s.length > 0);
    }

    // ── Event handlers ────────────────────────────────────────────────────────

    handleDaySelect(event) {
        this.selectedDay = event.currentTarget.dataset.day;
    }

    // ── Private helpers ───────────────────────────────────────────────────────

    parseSchedule(jsonStr) {
        if (!jsonStr) {
            this.parsedSchedule = {};
            return;
        }
        try {
            const parsed = JSON.parse(jsonStr);
            // Ensure it is an object, not an array or primitive
            this.parsedSchedule = (parsed && typeof parsed === 'object'
                && !Array.isArray(parsed)) ? parsed : {};
        } catch (e) {
            // If JSON.parse fails, treat the whole string as Monday's plan
            this.parsedSchedule = { monday: { focus: jsonStr, exercises: [] } };
        }
    }

    iconFor(typeOrName) {
        if (!typeOrName || typeof typeOrName !== 'string') return '🏋️';
        const key = typeOrName.toLowerCase();
        for (const [k, icon] of Object.entries(EXERCISE_ICONS)) {
            if (key.includes(k)) return icon;
        }
        return '🏋️';
    }

    /**
     * Safely extract a human-readable string from a wire error object.
     * Wire errors are objects like { body: { message: '...' }, status: 400 }
     * Binding the raw error object to the template causes "[object Object]".
     */
    extractErrorMessage(error) {
        if (!error) return 'An unknown error occurred.';
        if (typeof error === 'string') return error;
        // Apex AuraHandledException wraps message in body.message
        if (error.body) {
            if (typeof error.body.message === 'string') {
                return error.body.message;
            }
            // Some errors nest further: body.pageErrors[0].message
            if (Array.isArray(error.body.pageErrors)
                    && error.body.pageErrors.length > 0) {
                return error.body.pageErrors[0].message || 'Page error.';
            }
        }
        if (error.message && typeof error.message === 'string') {
            return error.message;
        }
        // Last resort — JSON stringify so at least it is readable
        try { return JSON.stringify(error); }
        catch (e) { return 'Could not load fitness plan.'; }
    }
}