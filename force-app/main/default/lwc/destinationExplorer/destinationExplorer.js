import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getFilterOptions from '@salesforce/apex/DestinationService.getFilterOptions';
import searchDestinations from '@salesforce/apex/DestinationService.searchDestinations';
import getDestinationDetails from '@salesforce/apex/DestinationService.getDestinationDetails';
import saveDestination from '@salesforce/apex/DestinationService.saveDestination';

const DEFAULT_NEW_DEST = () => ({
    Name: '',
    City__c: '',
    Country__c: '',
    Region__c: 'Asia',
    Category__c: 'Mountains',
    Best_Season__c: 'Year-Round',
    Estimated_Daily_Cost__c: 3500,
    Estimated_Cost__c: 17500,
    Image_URL__c: '',
    Emergency_Helpline__c: '112',
    Recommended_Activities__c: '',
    Description__c: '',
    Is_Popular__c: false,
    Is_Active__c: true,
});

export default class DestinationExplorer extends NavigationMixin(LightningElement) {
    searchTerm = '';
    selectedRegion = 'All';
    selectedCategory = 'All';
    selectedSeason = 'All';
    maxBudget = null;
    popularOnly = false;

    filterMeta = { regions: [], categories: [], seasons: [] };
    destinations = [];
    wiredResult;
    isLoading = true;
    isSaving = false;
    errorMessage = '';

    isDetailModalOpen = false;
    selectedDetail = { destination: {}, packages: [], alerts: [] };

    isCreateModalOpen = false;
    newDest = DEFAULT_NEW_DEST();

    @wire(getFilterOptions)
    wiredFilters({ data }) {
        if (data) {
            this.filterMeta = data;
        }
    }

    @wire(searchDestinations, {
        searchTerm: '$searchTerm',
        region: '$selectedRegion',
        category: '$selectedCategory',
        season: '$selectedSeason',
        maxBudget: '$parsedMaxBudget',
        popularOnly: '$popularOnly',
    })
    wiredDestinations(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.destinations = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.destinations = [];
            this.errorMessage = this.extractError(result.error);
        }
    }

    get parsedMaxBudget() {
        return this.maxBudget !== null && this.maxBudget !== '' ? Number(this.maxBudget) : null;
    }

    get regionOptions() {
        return this.toFilterOptions(this.filterMeta.regions);
    }

    get categoryOptions() {
        return this.toFilterOptions(this.filterMeta.categories);
    }

    get seasonOptions() {
        return this.toFilterOptions(this.filterMeta.seasons);
    }

    get plainRegionOptions() {
        return (this.filterMeta.regions || []).map((v) => ({ label: v, value: v }));
    }

    get plainCategoryOptions() {
        return (this.filterMeta.categories || []).map((v) => ({ label: v, value: v }));
    }

    get plainSeasonOptions() {
        return (this.filterMeta.seasons || []).map((v) => ({ label: v, value: v }));
    }

    get hasDestinations() {
        return !this.isLoading && this.destinations && this.destinations.length > 0;
    }

    get showEmptyState() {
        return !this.isLoading && (!this.destinations || this.destinations.length === 0) && !this.errorMessage;
    }

    toFilterOptions(items) {
        return [{ label: 'All', value: 'All' }, ...(items || []).map((v) => ({ label: v, value: v }))];
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
    }

    handleCategoryChange(event) {
        this.selectedCategory = event.detail.value;
    }

    handleRegionChange(event) {
        this.selectedRegion = event.detail.value;
    }

    handleSeasonChange(event) {
        this.selectedSeason = event.detail.value;
    }

    handleBudgetChange(event) {
        this.maxBudget = event.detail.value;
    }

    handlePopularToggle(event) {
        this.popularOnly = event.target.checked;
    }

    handleResetFilters() {
        this.searchTerm = '';
        this.selectedRegion = 'All';
        this.selectedCategory = 'All';
        this.selectedSeason = 'All';
        this.maxBudget = null;
        this.popularOnly = false;
    }

    async handleViewDetails(event) {
        const destinationId = event.detail.destinationId;
        this.isLoading = true;
        try {
            this.selectedDetail = await getDestinationDetails({ destinationId });
            this.isDetailModalOpen = true;
        } catch (err) {
            this.showToast('Unable to load destination', this.extractError(err), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleCloseDetailModal() {
        this.isDetailModalOpen = false;
    }

    handlePlanTrip(event) {
        const dest = event.detail.destination;
        this.dispatchPlanTrip(dest);
    }

    handlePlanFromModal() {
        const dest = this.selectedDetail.destination;
        this.isDetailModalOpen = false;
        this.dispatchPlanTrip(dest);
    }

    dispatchPlanTrip(dest) {
        this.dispatchEvent(
            new CustomEvent('plantrip', {
                detail: { destinationId: dest.Id, destination: dest },
                bubbles: true,
                composed: true,
            })
        );
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: {
                objectApiName: 'Trip__c',
                actionName: 'new',
            },
            state: {
                defaultFieldValues: `Destination__c=${dest.Id},Name=${encodeURIComponent('Trip to ' + dest.Name)}`,
            },
        });
    }

    handleOpenCreateModal() {
        this.newDest = DEFAULT_NEW_DEST();
        this.isCreateModalOpen = true;
    }

    handleCloseCreateModal() {
        this.isCreateModalOpen = false;
    }

    handleNewFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        this.newDest = { ...this.newDest, [field]: event.detail.value ?? event.target.value };
    }

    handleNewCheckboxChange(event) {
        const field = event.currentTarget.dataset.field;
        this.newDest = { ...this.newDest, [field]: event.target.checked };
    }

    async handleSaveDestination() {
        if (!this.newDest.Name || !this.newDest.City__c || !this.newDest.Country__c) {
            this.showToast('Missing required fields', 'Name, City, and Country are required.', 'warning');
            return;
        }
        this.isSaving = true;
        try {
            await saveDestination({ destinationRecord: this.newDest });
            this.showToast('Destination Saved', `${this.newDest.Name} added to TripSphere 360.`, 'success');
            this.isCreateModalOpen = false;
            await refreshApex(this.wiredResult);
        } catch (err) {
            this.showToast('Save Failed', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(error) {
        return error?.body?.message || error?.message || 'An unexpected error occurred.';
    }
}
