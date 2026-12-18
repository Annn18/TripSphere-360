import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getActiveDestinationsForPicker from '@salesforce/apex/TripService.getActiveDestinationsForPicker';
import saveTrip from '@salesforce/apex/TripService.saveTrip';

const DEFAULT_TRIP = () => {
    const start = new Date();
    start.setDate(start.getDate() + 14);
    const end = new Date(start);
    end.setDate(end.getDate() + 3);
    const fmt = (d) => d.toISOString().slice(0, 10);
    return {
        Name: '',
        Destination__c: '',
        Travel_Package__c: '',
        Status__c: 'Planning',
        Start_Date__c: fmt(start),
        End_Date__c: fmt(end),
        Budget__c: 25000,
        Number_of_Travellers__c: 1,
        Starting_Location__c: '',
        Weather_Preference__c: 'Warm & Sunny',
        Is_Group_Trip__c: false,
        Description__c: '',
    };
};

export default class TripCreator extends LightningElement {
    _tripRecord;
    trip = DEFAULT_TRIP();
    destinations = [];
    autoGenerateItinerary = true;
    isSaving = false;

    @api
    get tripRecord() {
        return this._tripRecord;
    }
    set tripRecord(val) {
        this._tripRecord = val;
        this.trip = val ? { ...DEFAULT_TRIP(), ...val } : DEFAULT_TRIP();
    }

    @wire(getActiveDestinationsForPicker)
    wiredDestinations({ data }) {
        if (data) {
            this.destinations = data;
        }
    }

    get isNewTrip() {
        return !this.trip?.Id;
    }

    get modalTitle() {
        return this.isNewTrip ? 'Plan a New Trip' : `Edit Trip: ${this.trip.Name}`;
    }

    get destinationOptions() {
        return (this.destinations || []).map((d) => ({
            label: `${d.Name} (${d.City__c}, ${d.Country__c})`,
            value: d.Id,
        }));
    }

    get packageOptions() {
        const dest = (this.destinations || []).find((d) => d.Id === this.trip.Destination__c);
        const pkgs = dest?.Travel_Packages__r || [];
        return pkgs.map((p) => ({
            label: `${p.Name} (${p.Duration_Days__c}d - INR ${p.Base_Price__c})`,
            value: p.Id,
        }));
    }

    get noPackagesForDestination() {
        return this.packageOptions.length === 0;
    }

    get statusOptions() {
        return ['Planning', 'Confirmed', 'Ongoing', 'Completed', 'Cancelled'].map((v) => ({ label: v, value: v }));
    }

    get weatherOptions() {
        return ['Cool & Crisp', 'Warm & Sunny', 'Tropical', 'Snowy', 'Mild'].map((v) => ({ label: v, value: v }));
    }

    handleFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        this.trip = { ...this.trip, [field]: event.detail.value ?? event.target.value };
    }

    handleNumberChange(event) {
        const field = event.currentTarget.dataset.field;
        const val = event.detail.value ?? event.target.value;
        this.trip = { ...this.trip, [field]: val !== '' && val !== null ? Number(val) : null };
    }

    handleCheckboxChange(event) {
        const field = event.currentTarget.dataset.field;
        this.trip = { ...this.trip, [field]: event.target.checked };
    }

    handleAutoGenToggle(event) {
        this.autoGenerateItinerary = event.target.checked;
    }

    handleDestinationChange(event) {
        const destId = event.detail.value;
        const dest = (this.destinations || []).find((d) => d.Id === destId);
        const updated = {
            ...this.trip,
            Destination__c: destId,
            Travel_Package__c: '',
        };
        if (dest && !this.trip.Name) {
            updated.Name = `Trip to ${dest.City__c || dest.Name}`;
        }
        if (dest?.Ideal_Weather__c) {
            updated.Weather_Preference__c = dest.Ideal_Weather__c;
        }
        this.trip = updated;
    }

    handlePackageChange(event) {
        const pkgId = event.detail.value;
        const dest = (this.destinations || []).find((d) => d.Id === this.trip.Destination__c);
        const pkg = (dest?.Travel_Packages__r || []).find((p) => p.Id === pkgId);
        const updated = { ...this.trip, Travel_Package__c: pkgId };
        if (pkg) {
            const travellers = this.trip.Number_of_Travellers__c || 1;
            updated.Budget__c = Number(pkg.Base_Price__c || 0) * travellers;
            if (pkg.Duration_Days__c && this.trip.Start_Date__c) {
                const s = new Date(this.trip.Start_Date__c);
                s.setDate(s.getDate() + Number(pkg.Duration_Days__c) - 1);
                updated.End_Date__c = s.toISOString().slice(0, 10);
            }
        }
        this.trip = updated;
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel'));
    }

    async handleSave() {
        if (!this.trip.Name || !this.trip.Start_Date__c || !this.trip.End_Date__c) {
            this.showToast('Missing Fields', 'Trip Title, Start Date, and End Date are required.', 'warning');
            return;
        }
        if (this.trip.End_Date__c < this.trip.Start_Date__c) {
            this.showToast('Invalid Dates', 'End Date cannot be earlier than Start Date.', 'error');
            return;
        }

        this.isSaving = true;
        try {
            const payload = { ...this.trip };
            if (!payload.Destination__c) delete payload.Destination__c;
            if (!payload.Travel_Package__c) delete payload.Travel_Package__c;

            const saved = await saveTrip({
                tripRecord: payload,
                autoGenerateItinerary: this.isNewTrip && this.autoGenerateItinerary,
            });
            this.showToast('Trip Saved', `"${saved.Name}" saved successfully.`, 'success');
            this.dispatchEvent(new CustomEvent('saved', { detail: { trip: saved } }));
        } catch (err) {
            this.showToast('Error Saving Trip', err?.body?.message || err?.message || 'Save failed.', 'error');
        } finally {
            this.isSaving = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
