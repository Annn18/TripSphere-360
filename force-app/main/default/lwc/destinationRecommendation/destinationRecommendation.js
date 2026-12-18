import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getFilterOptions from '@salesforce/apex/DestinationService.getFilterOptions';
import recommendDestinations from '@salesforce/apex/DestinationRecommendationService.recommendDestinations';

export default class DestinationRecommendation extends NavigationMixin(LightningElement) {
    form = {
        startingLocation: 'New Delhi',
        budget: 45000,
        durationDays: 5,
        travellerCount: 2,
        preferredCategory: 'All',
        preferredWeather: 'All',
        interests: [],
    };

    filterMeta = { categories: [], weatherOptions: [], interests: [] };
    results = [];
    isLoading = false;
    errorMessage = '';

    @wire(getFilterOptions)
    wiredFilters({ data }) {
        if (data) {
            this.filterMeta = data;
        }
    }

    get categoryOptions() {
        return [{ label: 'Any Category', value: 'All' }, ...(this.filterMeta.categories || []).map((v) => ({ label: v, value: v }))];
    }

    get weatherOptions() {
        return [{ label: 'Any Weather', value: 'All' }, ...(this.filterMeta.weatherOptions || []).map((v) => ({ label: v, value: v }))];
    }

    get interestOptions() {
        return (this.filterMeta.interests || []).map((v) => ({ label: v, value: v }));
    }

    get hasResults() {
        return !this.isLoading && this.results && this.results.length > 0;
    }

    get engineLabel() {
        return this.results?.[0]?.engineType || 'Rule-Based Apex Engine (AI-Ready Interface)';
    }

    handleInputChange(event) {
        const field = event.currentTarget.dataset.field;
        this.form = { ...this.form, [field]: event.detail.value ?? event.target.value };
    }

    handleNumberChange(event) {
        const field = event.currentTarget.dataset.field;
        const val = event.detail.value ?? event.target.value;
        this.form = { ...this.form, [field]: val !== '' && val !== null ? Number(val) : null };
    }

    handleInterestsChange(event) {
        this.form = { ...this.form, interests: event.detail.value };
    }

    async handleRunMatchmaker() {
        this.isLoading = true;
        this.errorMessage = '';
        try {
            this.results = await recommendDestinations({ request: this.form });
            if (this.results.length === 0) {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'No Active Destinations',
                        message: 'Add active destinations in Destination Explorer to compute matches.',
                        variant: 'info',
                    })
                );
            }
        } catch (err) {
            this.errorMessage = err?.body?.message || err?.message || 'Unable to compute recommendations.';
            this.dispatchEvent(new ShowToastEvent({ title: 'Matchmaker Error', message: this.errorMessage, variant: 'error' }));
        } finally {
            this.isLoading = false;
        }
    }

    handleCreateTrip(event) {
        const destId = event.currentTarget.dataset.id;
        const destName = event.currentTarget.dataset.name;
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: {
                objectApiName: 'Trip__c',
                actionName: 'new',
            },
            state: {
                defaultFieldValues: `Destination__c=${destId},Name=${encodeURIComponent('Trip to ' + destName)},Budget__c=${this.form.budget || 0},Number_of_Travellers__c=${this.form.travellerCount || 1},Starting_Location__c=${encodeURIComponent(this.form.startingLocation || '')}`,
            },
        });
    }
}
