import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getJourneyPlan from '@salesforce/apex/RouteIntegrationService.getJourneyPlan';
import applyOptimizedOrder from '@salesforce/apex/RouteIntegrationService.applyOptimizedOrder';

export default class JourneyMap extends LightningElement {
    @api recordId;
    @api tripId;

    plan;
    wiredResult;
    isLoading = true;
    isBusy = false;
    errorMessage = '';

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    @wire(getJourneyPlan, { tripId: '$effectiveTripId' })
    wiredPlan(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.plan = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = result.error?.body?.message || 'Unable to load route plan.';
        }
    }

    get hasPlan() {
        return Boolean(this.plan);
    }

    get canApplyOptimization() {
        return Boolean(this.plan?.optimizedActivityIds?.length > 1);
    }

    get mapMarkers() {
        return (this.plan?.currentStops || []).map((s, idx) => ({
            location: {
                Latitude: s.latitude,
                Longitude: s.longitude,
            },
            title: `${idx + 1}. ${s.title}`,
            description: `Day ${s.dayNumber} — ${s.locationName}`,
        }));
    }

    get optimizedStops() {
        return (this.plan?.optimizedStops || []).map((s, idx) => ({
            ...s,
            key: s.activityId || `stop-${idx}`,
            orderNum: idx + 1,
        }));
    }

    async handleApplyOptimizedOrder() {
        if (!this.plan?.optimizedActivityIds?.length) return;
        this.isBusy = true;
        try {
            await applyOptimizedOrder({ orderedActivityIds: this.plan.optimizedActivityIds });
            await refreshApex(this.wiredResult);
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Route Optimized',
                    message: 'Activity visiting order updated to minimize backtracking.',
                    variant: 'success',
                })
            );
        } catch (err) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Optimization Failed',
                    message: err?.body?.message || err?.message || 'Error applying optimized route.',
                    variant: 'error',
                })
            );
        } finally {
            this.isBusy = false;
        }
    }
}
