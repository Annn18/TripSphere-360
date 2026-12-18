import { LightningElement, api, wire } from 'lwc';
import getTripWorkspace from '@salesforce/apex/TripService.getTripWorkspace';

export default class TripDetails extends LightningElement {
    @api recordId;
    @api tripId;

    workspace;
    isLoading = true;
    errorMessage = '';

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    @wire(getTripWorkspace, { tripId: '$effectiveTripId' })
    wiredWorkspace({ data, error }) {
        this.isLoading = false;
        if (data) {
            this.workspace = data;
            this.errorMessage = '';
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load trip workspace.';
        }
    }

    get hasTrip() {
        return Boolean(this.workspace?.trip);
    }

    get trip() {
        return this.workspace?.trip || {};
    }

    get destinationName() {
        return this.trip?.Destination__r?.Name || 'Custom Destination';
    }

    get groupTripLabel() {
        return this.trip?.Is_Group_Trip__c ? 'Yes' : 'Solo / Personal';
    }

    get memberCount() {
        return this.workspace?.members?.length || 0;
    }

    get bookingCount() {
        return this.workspace?.bookings?.length || 0;
    }

    get expenseCount() {
        return this.workspace?.expenses?.length || 0;
    }

    get alerts() {
        return this.workspace?.alerts || [];
    }

    get alertCount() {
        return this.alerts.length;
    }
}
