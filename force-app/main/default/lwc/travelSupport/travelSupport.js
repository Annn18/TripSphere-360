import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getSupportCases from '@salesforce/apex/TravelSupportService.getSupportCases';
import createSupportCase from '@salesforce/apex/TravelSupportService.createSupportCase';
import updateCaseStatus from '@salesforce/apex/TravelSupportService.updateCaseStatus';
import getTrips from '@salesforce/apex/TripService.getTrips';

export default class TravelSupport extends LightningElement {
    @api recordId;
    @api tripId;

    statusFilter = 'All';
    rawCases = [];
    trips = [];
    wiredResult;
    isLoading = true;
    isBusy = false;
    errorMessage = '';

    isModalOpen = false;
    form = {};

    get effectiveTripId() {
        return this.tripId || this.recordId || null;
    }

    get needsTripPicker() {
        return !this.effectiveTripId;
    }

    @wire(getTrips, { statusFilter: 'All', timeframeFilter: 'All', searchTerm: '' })
    wiredTrips({ data }) {
        if (data) {
            this.trips = data;
        }
    }

    @wire(getSupportCases, { tripId: '$effectiveTripId', statusFilter: '$statusFilter' })
    wiredCases(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.rawCases = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error);
        }
    }

    get cases() {
        return (this.rawCases || []).map((c) => ({
            ...c,
            tripName: c.Trip__r?.Name || '',
            canEscalate: !c.IsEscalated && c.Status !== 'Closed',
            canClose: c.Status !== 'Closed',
        }));
    }

    get hasCases() {
        return !this.isLoading && this.cases.length > 0;
    }

    get showEmpty() {
        return !this.isLoading && this.cases.length === 0 && !this.errorMessage;
    }

    get statusFilterOptions() {
        return ['All', 'New', 'Working', 'Escalated', 'Closed'].map((v) => ({ label: v, value: v }));
    }

    get tripOptions() {
        return (this.trips || []).map((t) => ({ label: t.Name, value: t.Id }));
    }

    get categoryOptions() {
        return ['Booking Dispute', 'Cancellation Request', 'Refund Inquiry', 'Itinerary Change', 'Emergency SOS', 'General Support'].map(
            (v) => ({ label: v, value: v })
        );
    }

    get priorityOptions() {
        return ['Low', 'Medium', 'High'].map((v) => ({ label: v, value: v }));
    }

    handleFilterChange(event) {
        this.statusFilter = event.detail.value;
    }

    handleOpenModal() {
        this.form = {
            Trip__c: this.effectiveTripId || (this.trips[0]?.Id ?? ''),
            Subject: '',
            Travel_Issue_Category__c: 'General Support',
            Priority: 'Medium',
            Description: '',
        };
        this.isModalOpen = true;
    }

    handleCloseModal() {
        this.isModalOpen = false;
    }

    handleFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        this.form = { ...this.form, [field]: event.detail.value ?? event.target.value };
    }

    async handleSaveCase() {
        if (!this.form.Subject) {
            this.showToast('Missing Subject', 'Case Subject is required.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            const payload = { ...this.form };
            if (!payload.Trip__c) delete payload.Trip__c;
            await createSupportCase({ caseRecord: payload });
            this.isModalOpen = false;
            await refreshApex(this.wiredResult);
            this.showToast('Case Created', 'Your support request has been logged.', 'success');
        } catch (err) {
            this.showToast('Create Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleEscalate(event) {
        const caseId = event.currentTarget.dataset.id;
        this.isBusy = true;
        try {
            await updateCaseStatus({ caseId, status: 'Escalated', escalate: true });
            await refreshApex(this.wiredResult);
            this.showToast('Case Escalated', 'Case escalated to High priority.', 'warning');
        } catch (err) {
            this.showToast('Escalation Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleResolve(event) {
        const caseId = event.currentTarget.dataset.id;
        this.isBusy = true;
        try {
            await updateCaseStatus({ caseId, status: 'Closed', escalate: false });
            await refreshApex(this.wiredResult);
            this.showToast('Case Closed', 'Support case marked as Closed.', 'success');
        } catch (err) {
            this.showToast('Update Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(err) {
        return err?.body?.message || err?.message || 'Unexpected error.';
    }
}
