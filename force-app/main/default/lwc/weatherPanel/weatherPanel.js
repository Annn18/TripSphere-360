import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getTripWeather from '@salesforce/apex/WeatherIntegrationService.getTripWeather';

export default class WeatherPanel extends LightningElement {
    @api recordId;
    @api tripId;

    report;
    isLoading = false;
    errorMessage = '';

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    connectedCallback() {
        if (this.effectiveTripId) {
            this.loadWeather(false);
        }
    }

    get hasReport() {
        return Boolean(this.report);
    }

    get sourceBannerClass() {
        return this.report?.isDemoData ? 'ts-source-banner ts-source--demo' : 'ts-source-banner ts-source--live';
    }

    async loadWeather(saveAlertOnRisk) {
        if (!this.effectiveTripId) return;
        this.isLoading = true;
        this.errorMessage = '';
        try {
            this.report = await getTripWeather({ tripId: this.effectiveTripId, saveAlertOnRisk });
            if (saveAlertOnRisk) {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Weather Alert Saved',
                        message: 'Travel Alert recorded on this trip.',
                        variant: 'success',
                    })
                );
            }
        } catch (err) {
            this.errorMessage = err?.body?.message || err?.message || 'Unable to load weather forecast.';
        } finally {
            this.isLoading = false;
        }
    }

    handleRefresh() {
        this.loadWeather(false);
    }

    handleSaveAlert() {
        this.loadWeather(true);
    }
}
