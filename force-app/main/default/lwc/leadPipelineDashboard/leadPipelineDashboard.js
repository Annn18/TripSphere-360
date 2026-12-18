import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getPipelineSummary from '@salesforce/apex/LeadPipelineController.getPipelineSummary';
import createLeadRecord from '@salesforce/apex/LeadPipelineController.createLeadRecord';
import updateLeadStage from '@salesforce/apex/LeadPipelineController.updateLeadStage';

const PRIORITY_FILTER_OPTIONS = [
    { label: 'All Priorities', value: 'ALL' },
    { label: 'Hot', value: 'Hot' },
    { label: 'Warm', value: 'Warm' },
    { label: 'Cold', value: 'Cold' }
];

const RATING_OPTIONS = [
    { label: 'Hot', value: 'Hot' },
    { label: 'Warm', value: 'Warm' },
    { label: 'Cold', value: 'Cold' }
];

const EMPTY_LEAD = {
    firstName: '',
    lastName: '',
    company: '',
    title: '',
    email: '',
    phone: '',
    rating: 'Warm',
    estimatedBudget: null,
    nextFollowUpDate: null
};

export default class LeadPipelineDashboard extends NavigationMixin(LightningElement) {
    priorityFilterOptions = PRIORITY_FILTER_OPTIONS;
    ratingOptions = RATING_OPTIONS;

    searchTerm = '';
    debouncedSearchTerm = '';
    statusFilter = 'ALL';
    priorityFilter = 'ALL';
    selectedLeadId = null;

    summary = {
        totalLeads: 0,
        hotLeads: 0,
        warmLeads: 0,
        coldLeads: 0,
        totalPipelineBudget: 0,
        followUpsDueCount: 0
    };
    leads = [];
    statusOptions = [];
    statusFilterOptions = [{ label: 'All Stages', value: 'ALL' }];

    isLoading = false;
    isModalOpen = false;
    isCreating = false;
    newLead = { ...EMPTY_LEAD };

    searchTimeout;
    wiredSummaryResult;

    @wire(getPipelineSummary, {
        searchTerm: '$debouncedSearchTerm',
        statusFilter: '$statusFilter',
        priorityFilter: '$priorityFilter'
    })
    wiredPipeline(result) {
        this.wiredSummaryResult = result;
        const { data, error } = result;
        if (data) {
            this.summary = {
                totalLeads: data.totalLeads || 0,
                hotLeads: data.hotLeads || 0,
                warmLeads: data.warmLeads || 0,
                coldLeads: data.coldLeads || 0,
                totalPipelineBudget: data.totalPipelineBudget || 0,
                followUpsDueCount: data.followUpsDueCount || 0
            };
            this.statusOptions = data.statusOptions || [];
            this.statusFilterOptions = [
                { label: 'All Stages', value: 'ALL' },
                ...this.statusOptions
            ];
            this.leads = (data.leads || []).map((row) => ({
                ...row,
                hasBudget: row.estimatedBudget !== null && row.estimatedBudget !== undefined,
                tierBadgeClass: this.getTierBadgeClass(row.priorityTier),
                rowClass: row.id === this.selectedLeadId ? 'selected-row' : ''
            }));
        } else if (error) {
            this.showToast('Error loading pipeline', this.extractError(error), 'error');
        }
    }

    get hasLeads() {
        return this.leads.length > 0;
    }

    get mainColumnClass() {
        return this.selectedLeadId
            ? 'slds-col slds-size_1-of-1 slds-large-size_8-of-12'
            : 'slds-col slds-size_1-of-1';
    }

    getTierBadgeClass(tier) {
        if (tier === 'Hot') return 'tier-badge tier-hot';
        if (tier === 'Warm') return 'tier-badge tier-warm';
        return 'tier-badge tier-cold';
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
        clearTimeout(this.searchTimeout);
        this.searchTimeout = setTimeout(() => {
            this.debouncedSearchTerm = this.searchTerm;
        }, 250);
    }

    handleStatusFilterChange(event) {
        this.statusFilter = event.detail.value;
    }

    handlePriorityFilterChange(event) {
        this.priorityFilter = event.detail.value;
    }

    handleSelectLead(event) {
        this.selectedLeadId = event.currentTarget.dataset.id;
        this.leads = this.leads.map((row) => ({
            ...row,
            rowClass: row.id === this.selectedLeadId ? 'selected-row' : ''
        }));
    }

    handleClosePanel() {
        this.selectedLeadId = null;
        this.leads = this.leads.map((row) => ({ ...row, rowClass: '' }));
    }

    handleNavigateToLead(event) {
        const recordId = event.currentTarget.dataset.id;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId,
                objectApiName: 'Lead',
                actionName: 'view'
            }
        });
    }

    async handleStageChange(event) {
        const leadId = event.currentTarget.dataset.id;
        const newStatus = event.detail.value;
        this.isLoading = true;
        try {
            await updateLeadStage({ leadId, newStatus });
            await refreshApex(this.wiredSummaryResult);
            this.showToast('Stage Updated', `Lead stage changed to ${newStatus}.`, 'success');
        } catch (error) {
            this.showToast('Update Failed', this.extractError(error), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    async handleRefresh() {
        this.isLoading = true;
        try {
            await refreshApex(this.wiredSummaryResult);
        } finally {
            this.isLoading = false;
        }
    }

    async handleFollowUpChanged() {
        await refreshApex(this.wiredSummaryResult);
    }

    openNewLeadModal() {
        this.newLead = { ...EMPTY_LEAD };
        this.isModalOpen = true;
    }

    closeNewLeadModal() {
        this.isModalOpen = false;
    }

    handleNewLeadInput(event) {
        const { name, value } = event.target;
        this.newLead = { ...this.newLead, [name]: value };
    }

    async handleCreateLead() {
        const inputs = [...this.template.querySelectorAll('.slds-modal__content lightning-input')];
        const allValid = inputs.reduce((valid, input) => {
            input.reportValidity();
            return valid && input.checkValidity();
        }, true);

        if (!allValid) {
            return;
        }

        this.isCreating = true;
        try {
            const budgetValue =
                this.newLead.estimatedBudget === '' || this.newLead.estimatedBudget === null
                    ? null
                    : Number(this.newLead.estimatedBudget);

            const createdId = await createLeadRecord({
                firstName: this.newLead.firstName,
                lastName: this.newLead.lastName,
                company: this.newLead.company,
                title: this.newLead.title,
                email: this.newLead.email,
                phone: this.newLead.phone,
                rating: this.newLead.rating,
                estimatedBudget: budgetValue,
                nextFollowUpDate: this.newLead.nextFollowUpDate || null
            });

            this.isModalOpen = false;
            this.selectedLeadId = createdId;
            await refreshApex(this.wiredSummaryResult);
            this.showToast('Lead Created', 'New Lead created and scored automatically.', 'success');
        } catch (error) {
            this.showToast('Creation Failed', this.extractError(error), 'error');
        } finally {
            this.isCreating = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(error) {
        return error?.body?.message || error?.message || 'Unexpected error';
    }
}
