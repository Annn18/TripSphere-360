import { LightningElement, api, wire } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getExpenseSummary from '@salesforce/apex/ExpenseCalculationService.getExpenseSummary';
import createExpenseWithSplit from '@salesforce/apex/ExpenseCalculationService.createExpenseWithSplit';
import deleteExpense from '@salesforce/apex/ExpenseCalculationService.deleteExpense';

export default class ExpenseTracker extends LightningElement {
    @api recordId;
    @api tripId;

    summary;
    wiredResult;
    isLoading = true;
    isBusy = false;
    errorMessage = '';

    isModalOpen = false;
    form = {};
    customShareRows = [];

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    @wire(getExpenseSummary, { tripId: '$effectiveTripId' })
    wiredSummary(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.summary = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error);
        }
    }

    get hasData() {
        return Boolean(this.summary);
    }

    get formattedTotalExpenses() {
        return Number(this.summary?.totalExpenses || 0).toLocaleString('en-IN');
    }

    get formattedBudget() {
        return Number(this.summary?.tripBudget || 0).toLocaleString('en-IN');
    }

    get expenses() {
        return (this.summary?.expenses || []).map((e) => ({
            ...e,
            paidByName: e.Paid_By_Member__r?.Member_Name__c || 'Trip Organizer',
            formattedAmount: Number(e.Amount__c || 0).toLocaleString('en-IN'),
        }));
    }

    get memberOptions() {
        return (this.summary?.members || []).map((m) => ({
            label: m.Member_Name__c || m.Name,
            value: m.Id,
        }));
    }

    get categoryOptions() {
        return ['Accommodation', 'Transport', 'Food & Dining', 'Activities', 'Shopping', 'Emergency', 'Fees & Permits', 'Other'].map(
            (v) => ({ label: v, value: v })
        );
    }

    get splitOptions() {
        return [
            { label: 'Split Equally', value: 'Equal' },
            { label: 'Custom Amounts', value: 'Custom' },
            { label: 'Personal (No Split)', value: 'Personal' },
        ];
    }

    get isEqualSplit() {
        return this.form?.splitType === 'Equal' && this.memberOptions.length > 0;
    }

    get isCustomSplit() {
        return this.form?.splitType === 'Custom';
    }

    handleOpenModal() {
        const allMemberIds = (this.summary?.members || []).map((m) => m.Id);
        this.form = {
            tripId: this.effectiveTripId,
            title: '',
            category: 'Food & Dining',
            amount: 0,
            expenseDate: new Date().toISOString().slice(0, 10),
            paidByMemberId: allMemberIds[0] || null,
            splitType: 'Equal',
            participantMemberIds: allMemberIds,
            notes: '',
        };
        this.rebuildCustomRows();
        this.isModalOpen = true;
    }

    handleCloseModal() {
        this.isModalOpen = false;
    }

    rebuildCustomRows() {
        const members = this.summary?.members || [];
        const amt = Number(this.form.amount || 0);
        const each = members.length ? Number((amt / members.length).toFixed(2)) : 0;
        this.customShareRows = members.map((m) => ({
            memberId: m.Id,
            memberName: m.Member_Name__c || m.Name,
            shareAmount: each,
        }));
    }

    handleFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        this.form = { ...this.form, [field]: event.detail.value ?? event.target.value };
    }

    handleNumberChange(event) {
        const field = event.currentTarget.dataset.field;
        const val = event.detail.value ?? event.target.value;
        this.form = { ...this.form, [field]: val !== '' && val !== null ? Number(val) : 0 };
        if (this.form.splitType === 'Custom') {
            this.rebuildCustomRows();
        }
    }

    handleSplitTypeChange(event) {
        this.form = { ...this.form, splitType: event.detail.value };
        if (this.form.splitType === 'Custom') {
            this.rebuildCustomRows();
        }
    }

    handleParticipantsChange(event) {
        this.form = { ...this.form, participantMemberIds: event.detail.value };
    }

    handleCustomShareChange(event) {
        const mId = event.currentTarget.dataset.memberId;
        const val = Number(event.detail.value ?? event.target.value ?? 0);
        this.customShareRows = this.customShareRows.map((r) => (r.memberId === mId ? { ...r, shareAmount: val } : r));
    }

    async handleSaveExpense() {
        if (!this.form.title || !this.form.amount || this.form.amount <= 0) {
            this.showToast('Invalid Expense', 'Title and a positive Amount are required.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            const request = {
                ...this.form,
                customShares:
                    this.form.splitType === 'Custom'
                        ? this.customShareRows.map((r) => ({ memberId: r.memberId, shareAmount: r.shareAmount }))
                        : [],
            };
            await createExpenseWithSplit({ request });
            this.isModalOpen = false;
            await refreshApex(this.wiredResult);
            this.showToast('Expense Logged', `"${this.form.title}" saved and split.`, 'success');
        } catch (err) {
            this.showToast('Save Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleDeleteExpense(event) {
        const expenseId = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;
        const ok = await LightningConfirm.open({
            message: `Delete expense "${name}" and recalculate group balances?`,
            variant: 'header',
            label: 'Confirm Expense Deletion',
            theme: 'warning',
        });
        if (!ok) return;

        this.isBusy = true;
        try {
            await deleteExpense({ expenseId });
            await refreshApex(this.wiredResult);
            this.showToast('Expense Deleted', `"${name}" removed.`, 'info');
        } catch (err) {
            this.showToast('Delete Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleRefresh() {
        await refreshApex(this.wiredResult);
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(err) {
        return err?.body?.message || err?.message || 'Unexpected error.';
    }
}
