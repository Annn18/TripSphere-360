import { LightningElement, api, wire } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getSosWorkspace from '@salesforce/apex/TravelSupportService.getSosWorkspace';
import saveEmergencyContact from '@salesforce/apex/TravelSupportService.saveEmergencyContact';
import deleteEmergencyContact from '@salesforce/apex/TravelSupportService.deleteEmergencyContact';
import raiseSosRequest from '@salesforce/apex/TravelSupportService.raiseSosRequest';

export default class TravelSOS extends LightningElement {
    @api recordId;
    @api tripId;

    workspace;
    wiredResult;
    isLoading = true;
    isBusy = false;
    errorMessage = '';

    isSosModalOpen = false;
    sosCategory = 'Medical Assistance';
    sosDetails = '';

    isContactModalOpen = false;
    contactForm = {};

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    @wire(getSosWorkspace, { tripId: '$effectiveTripId' })
    wiredSos(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.workspace = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = result.error?.body?.message || 'Unable to load SOS workspace.';
        }
    }

    get hasData() {
        return Boolean(this.workspace);
    }

    get helplineLabel() {
        return this.workspace?.emergencyHelpline || '112 / Local Emergency Services';
    }

    get notesLabel() {
        return this.workspace?.emergencyNotes || 'Save local embassy, hospital, and travel insurance contacts below.';
    }

    get sosCategoryOptions() {
        return [
            'Medical Assistance',
            'Lost Passport / Documents',
            'Flight / Transit Stranded',
            'Safety / Security Issue',
            'Natural Disaster / Weather',
        ].map((v) => ({ label: v, value: v }));
    }

    get relationshipOptions() {
        return ['Spouse / Partner', 'Parent', 'Sibling', 'Friend', 'Travel Companion', 'Embassy / Consulate', 'Medical', 'Other'].map(
            (v) => ({ label: v, value: v })
        );
    }

    handleOpenSosModal() {
        this.sosDetails = '';
        this.isSosModalOpen = true;
    }

    handleCloseSosModal() {
        this.isSosModalOpen = false;
    }

    handleSosCatChange(event) {
        this.sosCategory = event.detail.value;
    }

    handleSosDetailsChange(event) {
        this.sosDetails = event.detail.value ?? event.target.value;
    }

    async handleSubmitSos() {
        if (!this.sosDetails) {
            this.showToast('Missing Details', 'Please describe the emergency situation.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            await raiseSosRequest({
                tripId: this.effectiveTripId,
                category: this.sosCategory,
                details: this.sosDetails,
            });
            this.isSosModalOpen = false;
            await refreshApex(this.wiredResult);
            this.showToast('SOS Request Submitted', 'Urgent support Case & Alert created.', 'warning');
        } catch (err) {
            this.showToast('SOS Error', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    handleOpenContactModal() {
        this.contactForm = {
            Trip__c: this.effectiveTripId,
            Name: '',
            Relationship__c: 'Friend',
            Phone__c: '',
            Email__c: '',
            Insurance_Policy_Number__c: '',
            Medical_Notes__c: '',
            Is_Primary__c: false,
        };
        this.isContactModalOpen = true;
    }

    handleCloseContactModal() {
        this.isContactModalOpen = false;
    }

    handleContactFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        this.contactForm = { ...this.contactForm, [field]: event.detail.value ?? event.target.value };
    }

    handlePrimaryToggle(event) {
        this.contactForm = { ...this.contactForm, Is_Primary__c: event.target.checked };
    }

    async handleSaveContact() {
        if (!this.contactForm.Name || !this.contactForm.Phone__c) {
            this.showToast('Missing Fields', 'Name and Phone are required.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            await saveEmergencyContact({ contactRecord: this.contactForm });
            this.isContactModalOpen = false;
            await refreshApex(this.wiredResult);
            this.showToast('Contact Saved', `${this.contactForm.Name} added.`, 'success');
        } catch (err) {
            this.showToast('Save Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleDeleteContact(event) {
        const contactId = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;
        const ok = await LightningConfirm.open({
            message: `Remove emergency contact "${name}"?`,
            variant: 'header',
            label: 'Confirm Contact Removal',
            theme: 'warning',
        });
        if (!ok) return;

        this.isBusy = true;
        try {
            await deleteEmergencyContact({ contactId });
            await refreshApex(this.wiredResult);
            this.showToast('Removed', `${name} deleted.`, 'info');
        } catch (err) {
            this.showToast('Delete Failed', this.extractError(err), 'error');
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
