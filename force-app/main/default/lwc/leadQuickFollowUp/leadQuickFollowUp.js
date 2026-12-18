import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLeadDetails from '@salesforce/apex/LeadPipelineController.getLeadDetails';
import logFollowUp from '@salesforce/apex/LeadPipelineController.logFollowUp';
import toggleFollowUpComplete from '@salesforce/apex/LeadPipelineController.toggleFollowUpComplete';

const TYPE_OPTIONS = [
    { label: 'Call', value: 'Call' },
    { label: 'Email', value: 'Email' },
    { label: 'Demo', value: 'Demo' },
    { label: 'Meeting', value: 'Meeting' }
];

const OUTCOME_OPTIONS = [
    { label: 'Scheduled', value: 'Scheduled' },
    { label: 'Interested', value: 'Interested' },
    { label: 'Callback Requested', value: 'Callback Requested' },
    { label: 'No Answer', value: 'No Answer' },
    { label: 'Qualified', value: 'Qualified' },
    { label: 'Disqualified', value: 'Disqualified' }
];

export default class LeadQuickFollowUp extends LightningElement {
    @api recordId;

    typeOptions = TYPE_OPTIONS;
    outcomeOptions = OUTCOME_OPTIONS;

    followUpType = 'Call';
    outcome = 'Scheduled';
    followUpDate = new Date().toISOString().slice(0, 10);
    completed = false;
    notes = '';

    lead;
    followUps = [];
    isLoading = false;
    isSaving = false;
    wiredDetailsResult;

    @wire(getLeadDetails, { leadId: '$recordId' })
    wiredDetails(result) {
        this.wiredDetailsResult = result;
        const { data, error } = result;
        if (data) {
            this.lead = data.lead;
            this.followUps = (data.followUps || []).map((fu) => ({
                ...fu,
                statusLabel: fu.completed ? 'Completed' : 'Open',
                toggleIcon: fu.completed ? 'utility:check' : 'utility:check',
                toggleVariant: fu.completed ? 'brand' : 'border-filled',
                toggleLabel: fu.completed ? 'Mark as Open' : 'Mark as Completed'
            }));
        } else if (error) {
            this.showToast('Error loading lead details', this.extractError(error), 'error');
        }
    }

    get hasFollowUps() {
        return this.followUps.length > 0;
    }

    get scoreBarStyle() {
        const score = this.lead?.leadScore || 0;
        return `width: ${Math.min(100, Math.max(0, score))}%;`;
    }

    get tierBadgeClass() {
        const tier = this.lead?.priorityTier || 'Cold';
        if (tier === 'Hot') return 'tier-badge tier-hot';
        if (tier === 'Warm') return 'tier-badge tier-warm';
        return 'tier-badge tier-cold';
    }

    handleFieldChange(event) {
        const { name, value } = event.target;
        this[name] = value;
    }

    handleCheckboxChange(event) {
        this.completed = event.target.checked;
    }

    async handleSaveFollowUp() {
        if (!this.recordId) return;
        this.isSaving = true;
        try {
            await logFollowUp({
                leadId: this.recordId,
                followUpType: this.followUpType,
                outcome: this.outcome,
                followUpDate: this.followUpDate,
                notes: this.notes,
                completed: this.completed
            });
            this.notes = '';
            this.completed = false;
            await refreshApex(this.wiredDetailsResult);
            this.dispatchEvent(new CustomEvent('followupchanged'));
            this.showToast('Saved', 'Sales follow-up logged and Lead Score updated.', 'success');
        } catch (error) {
            this.showToast('Save Failed', this.extractError(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleToggleComplete(event) {
        const followUpId = event.currentTarget.dataset.id;
        const currentlyCompleted = event.currentTarget.dataset.completed === 'true';
        this.isLoading = true;
        try {
            await toggleFollowUpComplete({
                followUpId,
                completed: !currentlyCompleted
            });
            await refreshApex(this.wiredDetailsResult);
            this.dispatchEvent(new CustomEvent('followupchanged'));
        } catch (error) {
            this.showToast('Update Failed', this.extractError(error), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(error) {
        return error?.body?.message || error?.message || 'Unexpected error';
    }
}
