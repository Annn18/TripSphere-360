import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getTripDocuments from '@salesforce/apex/TravelSupportService.getTripDocuments';
import tagUploadedDocuments from '@salesforce/apex/TravelSupportService.tagUploadedDocuments';
import deleteTripDocument from '@salesforce/apex/TravelSupportService.deleteTripDocument';

export default class TravelWallet extends NavigationMixin(LightningElement) {
    @api recordId;
    @api tripId;

    selectedCategory = 'Booking Confirmation';
    rawDocs = [];
    wiredResult;
    isLoading = true;
    errorMessage = '';

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    get acceptedFormats() {
        return ['.pdf', '.png', '.jpg', '.jpeg', '.doc', '.docx', '.txt'];
    }

    get categoryOptions() {
        return ['Booking Confirmation', 'Flight / Train Ticket', 'Hotel Voucher', 'Expense Receipt', 'Passport / Visa', 'Travel Insurance'].map(
            (v) => ({ label: v, value: v })
        );
    }

    @wire(getTripDocuments, { tripId: '$effectiveTripId' })
    wiredDocs(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.rawDocs = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = result.error?.body?.message || 'Unable to load wallet documents.';
        }
    }

    get documents() {
        return (this.rawDocs || []).map((d) => ({
            ...d,
            extLabel: (d.fileExtension || 'FILE').toUpperCase(),
            sizeLabel: d.contentSize ? `${Math.max(1, Math.round(d.contentSize / 1024))} KB` : '1 KB',
        }));
    }

    get hasDocs() {
        return !this.isLoading && this.documents.length > 0;
    }

    get showEmpty() {
        return !this.isLoading && this.documents.length === 0 && !this.errorMessage;
    }

    handleCategoryChange(event) {
        this.selectedCategory = event.detail.value;
    }

    async handleUploadFinished(event) {
        const uploadedFiles = event.detail.files || [];
        const docIds = uploadedFiles.map((f) => f.documentId).filter(Boolean);
        try {
            if (docIds.length) {
                await tagUploadedDocuments({ contentDocumentIds: docIds, category: this.selectedCategory });
            }
            await refreshApex(this.wiredResult);
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Upload Complete',
                    message: `${uploadedFiles.length} document(s) stored in Digital Travel Wallet.`,
                    variant: 'success',
                })
            );
        } catch (err) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Tagging Warning',
                    message: err?.body?.message || 'File uploaded, but category tag could not be saved.',
                    variant: 'warning',
                })
            );
        }
    }

    handlePreview(event) {
        const docId = event.currentTarget.dataset.id;
        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: { pageName: 'filePreview' },
            state: { selectedRecordId: docId },
        });
    }

    async handleDelete(event) {
        const docId = event.currentTarget.dataset.id;
        const title = event.currentTarget.dataset.title;
        const ok = await LightningConfirm.open({
            message: `Delete "${title}" from your Travel Wallet?`,
            variant: 'header',
            label: 'Confirm Document Deletion',
            theme: 'error',
        });
        if (!ok) return;

        try {
            await deleteTripDocument({ contentDocumentId: docId });
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new ShowToastEvent({ title: 'Document Deleted', message: `${title} removed.`, variant: 'info' }));
        } catch (err) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Delete Failed',
                    message: err?.body?.message || err?.message || 'Unable to delete file.',
                    variant: 'error',
                })
            );
        }
    }
}
