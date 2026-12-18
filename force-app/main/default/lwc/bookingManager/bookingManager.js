import { LightningElement, api, wire } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getBookingsForTrip from '@salesforce/apex/BookingService.getBookingsForTrip';
import getAllBookings from '@salesforce/apex/BookingService.getAllBookings';
import getTrips from '@salesforce/apex/TripService.getTrips';
import saveBooking from '@salesforce/apex/BookingService.saveBooking';
import updateBookingStatus from '@salesforce/apex/BookingService.updateBookingStatus';
import deleteBooking from '@salesforce/apex/BookingService.deleteBooking';

export default class BookingManager extends LightningElement {
    @api recordId;
    @api tripId;

    rawBookings = [];
    tripList = [];
    wiredTripResult;
    wiredAllResult;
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
            this.tripList = data;
        }
    }

    @wire(getBookingsForTrip, { tripId: '$effectiveTripId' })
    wiredTripBookings(result) {
        if (!this.effectiveTripId) return;
        this.wiredTripResult = result;
        this.isLoading = false;
        if (result.data) {
            this.rawBookings = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error);
        }
    }

    @wire(getAllBookings, { statusFilter: 'All', typeFilter: 'All' })
    wiredAllBookings(result) {
        if (this.effectiveTripId) return;
        this.wiredAllResult = result;
        this.isLoading = false;
        if (result.data) {
            this.rawBookings = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error);
        }
    }

    get bookings() {
        return (this.rawBookings || []).map((b) => ({
            ...b,
            tripName: b.Trip__r?.Name || '',
            refLabel: b.Booking_Reference__c || 'Pending Reference',
            statusClass: `ts-status-pill ts-status--${(b.Status__c || 'Pending').toLowerCase()}`,
            canConfirm: b.Status__c === 'Pending' || b.Status__c === 'Failed',
            canCancel: b.Status__c !== 'Cancelled' && b.Status__c !== 'Completed',
        }));
    }

    get hasBookings() {
        return !this.isLoading && this.bookings.length > 0;
    }

    get showEmpty() {
        return !this.isLoading && this.bookings.length === 0 && !this.errorMessage;
    }

    get modalTitle() {
        return this.form?.Id ? 'Edit Booking' : 'Add Simulated / Manual Booking';
    }

    get tripOptions() {
        return (this.tripList || []).map((t) => ({ label: t.Name, value: t.Id }));
    }

    get typeOptions() {
        return ['Hotel', 'Flight', 'Train', 'Bus', 'Cab', 'Activities'].map((v) => ({ label: v, value: v }));
    }

    get statusOptions() {
        return ['Pending', 'Confirmed', 'Cancelled', 'Completed', 'Failed'].map((v) => ({ label: v, value: v }));
    }

    handleOpenNew() {
        this.form = {
            Trip__c: this.effectiveTripId || (this.tripList[0]?.Id ?? ''),
            Booking_Type__c: 'Hotel',
            Provider_Name__c: '',
            Booking_Reference__c: '',
            Status__c: 'Pending',
            Amount__c: 0,
            Booking_Date__c: new Date().toISOString().slice(0, 10),
            Check_In_Date__c: null,
            Check_Out_Date__c: null,
            Confirmation_Notes__c: '',
            Is_Simulated__c: true,
        };
        this.isModalOpen = true;
    }

    handleEdit(event) {
        const id = event.currentTarget.dataset.id;
        const found = this.rawBookings.find((b) => b.Id === id);
        if (!found) return;
        this.form = { ...found };
        this.isModalOpen = true;
    }

    handleCloseModal() {
        this.isModalOpen = false;
    }

    handleFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        this.form = { ...this.form, [field]: event.detail.value ?? event.target.value };
    }

    handleNumberChange(event) {
        const field = event.currentTarget.dataset.field;
        const val = event.detail.value ?? event.target.value;
        this.form = { ...this.form, [field]: val !== '' && val !== null ? Number(val) : 0 };
    }

    handleCheckboxChange(event) {
        const field = event.currentTarget.dataset.field;
        this.form = { ...this.form, [field]: event.target.checked };
    }

    async handleSave() {
        if (!this.form.Trip__c || !this.form.Provider_Name__c) {
            this.showToast('Missing Fields', 'Trip and Provider Name are required.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            const payload = { ...this.form };
            delete payload.Trip__r;
            delete payload.Traveller__r;
            await saveBooking({ bookingRecord: payload });
            this.isModalOpen = false;
            await this.refreshData();
            this.showToast('Booking Saved', `${payload.Provider_Name__c} booking saved.`, 'success');
        } catch (err) {
            this.showToast('Save Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleStatusChange(event) {
        const bookingId = event.currentTarget.dataset.id;
        const newStatus = event.currentTarget.dataset.status;
        this.isBusy = true;
        try {
            await updateBookingStatus({ bookingId, newStatus, reason: 'Updated via Booking Manager' });
            await this.refreshData();
            this.showToast('Booking Updated', `Status changed to ${newStatus}.`, 'success');
        } catch (err) {
            this.showToast('Update Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleCancelBooking(event) {
        const bookingId = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;
        const ok = await LightningConfirm.open({
            message: `Cancel booking with "${name}"?`,
            variant: 'header',
            label: 'Confirm Booking Cancellation',
            theme: 'warning',
        });
        if (!ok) return;

        this.isBusy = true;
        try {
            await updateBookingStatus({ bookingId, newStatus: 'Cancelled', reason: 'Cancelled by traveller' });
            await this.refreshData();
            this.showToast('Booking Cancelled', `"${name}" marked as Cancelled.`, 'info');
        } catch (err) {
            this.showToast('Cancellation Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleDelete(event) {
        const bookingId = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;
        const ok = await LightningConfirm.open({
            message: `Permanently delete booking record "${name}"?`,
            variant: 'header',
            label: 'Confirm Delete',
            theme: 'error',
        });
        if (!ok) return;

        this.isBusy = true;
        try {
            await deleteBooking({ bookingId });
            await this.refreshData();
            this.showToast('Booking Deleted', `"${name}" deleted.`, 'info');
        } catch (err) {
            this.showToast('Delete Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async refreshData() {
        if (this.wiredTripResult) await refreshApex(this.wiredTripResult);
        if (this.wiredAllResult) await refreshApex(this.wiredAllResult);
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(err) {
        return err?.body?.message || err?.message || 'Unexpected error.';
    }
}
