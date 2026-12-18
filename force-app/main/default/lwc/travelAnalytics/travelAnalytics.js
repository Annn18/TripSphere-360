import { LightningElement, wire } from 'lwc';
import getTravelAnalytics from '@salesforce/apex/TripDashboardController.getTravelAnalytics';

export default class TravelAnalytics extends LightningElement {
    analytics;
    isLoading = true;
    errorMessage = '';

    @wire(getTravelAnalytics)
    wiredAnalytics({ data, error }) {
        this.isLoading = false;
        if (data) {
            this.analytics = data;
            this.errorMessage = '';
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load travel analytics.';
        }
    }

    get hasData() {
        return Boolean(this.analytics);
    }

    get expenseRows() {
        return this.decorate(this.analytics?.expensesByCategory);
    }

    get statusRows() {
        return this.decorate(this.analytics?.tripsByStatus);
    }

    get destinationRows() {
        return this.decorate(this.analytics?.topDestinations);
    }

    decorate(list) {
        return (list || []).map((item) => {
            const pct = Math.min(100, Math.max(4, Number(item.sharePct || 0)));
            return {
                ...item,
                formattedAmount: Number(item.amount || 0).toLocaleString('en-IN'),
                barStyle: `width: ${pct}%;`,
            };
        });
    }
}
