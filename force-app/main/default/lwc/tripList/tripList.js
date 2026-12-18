import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getTrips from '@salesforce/apex/TripService.getTrips';
import cancelTrip from '@salesforce/apex/TripService.cancelTrip';

export default class TripList extends NavigationMixin(LightningElement) {
    statusFilter = 'All';
    timeframeFilter = 'All';
    searchTerm = '';
    rawTrips = [];
    wiredResult;
    isLoading = true;
    errorMessage = '';

    isCreatorOpen = false;
    editingTrip = null;

    @wire(getTrips, {
        statusFilter: '$statusFilter',
        timeframeFilter: '$timeframeFilter',
        searchTerm: '$searchTerm',
    })
    wiredTrips(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.rawTrips = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.rawTrips = [];
            this.errorMessage = result.error?.body?.message || 'Unable to load trips.';
        }
    }

    get timeframeOptions() {
        return [
            { label: 'All Trips', value: 'All' },
            { label: 'Upcoming & Active', value: 'Upcoming' },
            { label: 'Completed & Past', value: 'Completed' },
        ];
    }

    get statusOptions() {
        return ['All', 'Planning', 'Confirmed', 'Ongoing', 'Completed', 'Cancelled'].map((v) => ({
            label: v,
            value: v,
        }));
    }

    get trips() {
        return (this.rawTrips || []).map((t) => {
            const budget = Number(t.Budget__c || 0);
            const expense = Number(t.Actual_Expense__c || 0);
            const pct = budget > 0 ? Math.min(100, Math.round((expense / budget) * 100)) : 0;
            const barColor = expense > budget && budget > 0 ? '#dc2626' : '#0d9488';
            return {
                ...t,
                destinationLabel: t.Destination__r?.Name || 'Custom Destination',
                formattedBudget: budget.toLocaleString('en-IN'),
                formattedExpense: expense.toLocaleString('en-IN'),
                progressStyle: `width: ${pct}%; background: ${barColor};`,
                statusClass: `ts-status-pill ts-status--${(t.Status__c || 'Planning').toLowerCase()}`,
                canCancel: t.Status__c !== 'Cancelled' && t.Status__c !== 'Completed',
            };
        });
    }

    get hasTrips() {
        return !this.isLoading && this.trips.length > 0;
    }

    get showEmptyState() {
        return !this.isLoading && this.trips.length === 0 && !this.errorMessage;
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
    }

    handleTimeframeChange(event) {
        this.timeframeFilter = event.detail.value;
    }

    handleStatusChange(event) {
        this.statusFilter = event.detail.value;
    }

    handleNewTrip() {
        this.editingTrip = null;
        this.isCreatorOpen = true;
    }

    handleEditTrip(event) {
        const tripId = event.currentTarget.dataset.id;
        this.editingTrip = this.rawTrips.find((t) => t.Id === tripId) || null;
        this.isCreatorOpen = true;
    }

    handleCloseCreator() {
        this.isCreatorOpen = false;
    }

    async handleTripSaved() {
        this.isCreatorOpen = false;
        await refreshApex(this.wiredResult);
    }

    handleOpenTrip(event) {
        const tripId = event.currentTarget.dataset.id;
        this.dispatchEvent(new CustomEvent('opentrip', { detail: { tripId }, bubbles: true, composed: true }));
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: tripId,
                objectApiName: 'Trip__c',
                actionName: 'view',
            },
        });
    }

    async handleCancelTrip(event) {
        const tripId = event.currentTarget.dataset.id;
        const tripName = event.currentTarget.dataset.name;
        const confirmed = await LightningConfirm.open({
            message: `Are you sure you want to cancel "${tripName}"?`,
            variant: 'header',
            label: 'Confirm Trip Cancellation',
            theme: 'warning',
        });
        if (!confirmed) return;

        try {
            await cancelTrip({ tripId, reason: 'Cancelled via TripSphere 360 Trip List' });
            this.dispatchEvent(new ShowToastEvent({ title: 'Trip Cancelled', message: `"${tripName}" marked as Cancelled.`, variant: 'info' }));
            await refreshApex(this.wiredResult);
        } catch (err) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Cancellation Failed',
                    message: err?.body?.message || err?.message || 'Unable to cancel trip.',
                    variant: 'error',
                })
            );
        }
    }
}
