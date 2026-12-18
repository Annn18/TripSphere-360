import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import { subscribe, unsubscribe, onError } from 'lightning/empApi';
import getHomeDashboard from '@salesforce/apex/TripDashboardController.getHomeDashboard';
import markAlertRead from '@salesforce/apex/TravelAlertService.markAlertRead';

export default class TripSphereDashboard extends NavigationMixin(LightningElement) {
    rawSummary;
    wiredResult;
    isLoading = true;
    errorMessage = '';
    isCreatorOpen = false;
    prefillTrip = null;

    channelName = '/event/Travel_Alert_Event__e';
    subscription = null;

    connectedCallback() {
        this.registerEmpListener();
    }

    disconnectedCallback() {
        if (this.subscription) {
            unsubscribe(this.subscription, () => {});
            this.subscription = null;
        }
    }

    @wire(getHomeDashboard)
    wiredDashboard(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.rawSummary = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = result.error?.body?.message || 'Unable to load dashboard.';
        }
    }

    get hasData() {
        return Boolean(this.rawSummary);
    }

    get welcomeName() {
        return this.rawSummary?.currentUserName || 'Traveller';
    }

    get summary() {
        if (!this.rawSummary) return {};
        return {
            ...this.rawSummary,
            travelAlerts: (this.rawSummary.travelAlerts || []).map((a) => ({
                ...a,
                unread: !a.Is_Read__c,
            })),
        };
    }

    get utilizationBarStyle() {
        const pct = Math.min(100, Number(this.rawSummary?.budgetUtilizationPct || 0));
        const color = Number(this.rawSummary?.budgetUtilizationPct || 0) > 100 ? '#dc2626' : '#0d9488';
        return `width: ${pct}%; background: ${color};`;
    }

    registerEmpListener() {
        onError(() => {});
        subscribe(this.channelName, -1, (response) => {
            const payload = response?.data?.payload;
            if (payload?.Title__c) {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: payload.Title__c,
                        message: payload.Message__c || '',
                        variant: payload.Severity__c === 'High' || payload.Severity__c === 'Critical' ? 'warning' : 'info',
                    })
                );
            }
            if (this.wiredResult) {
                refreshApex(this.wiredResult);
            }
        })
            .then((resp) => {
                this.subscription = resp;
            })
            .catch(() => {});
    }

    handleOpenCreator() {
        this.prefillTrip = null;
        this.isCreatorOpen = true;
    }

    handlePlanFromCard(event) {
        const dest = event.detail.destination;
        this.prefillTrip = {
            Name: `Trip to ${dest.City__c || dest.Name}`,
            Destination__c: dest.Id,
            Budget__c: dest.Estimated_Cost__c || 25000,
        };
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
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: tripId, objectApiName: 'Trip__c', actionName: 'view' },
        });
    }

    async handleMarkRead(event) {
        const alertId = event.currentTarget.dataset.id;
        try {
            await markAlertRead({ alertId });
            await refreshApex(this.wiredResult);
        } catch (err) {
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Update Failed', message: err?.body?.message || 'Error', variant: 'error' })
            );
        }
    }

    handleNavigateExplorer() {
        this[NavigationMixin.Navigate]({ type: 'standard__navItemPage', attributes: { apiName: 'Destination_Explorer' } });
    }

    handleNavigateMatchmaker() {
        this[NavigationMixin.Navigate]({ type: 'standard__navItemPage', attributes: { apiName: 'Smart_Matchmaker' } });
    }

    handleNavigateTrips() {
        this[NavigationMixin.Navigate]({ type: 'standard__navItemPage', attributes: { apiName: 'My_Trips' } });
    }

    handleNavigateBookings() {
        this[NavigationMixin.Navigate]({ type: 'standard__navItemPage', attributes: { apiName: 'Bookings_Hub' } });
    }
}
