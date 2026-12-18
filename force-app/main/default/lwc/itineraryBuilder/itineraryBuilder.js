import { LightningElement, api, wire } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getTripItinerary from '@salesforce/apex/ItineraryService.getTripItinerary';
import ensureItineraryDays from '@salesforce/apex/ItineraryService.ensureItineraryDays';
import saveItineraryDay from '@salesforce/apex/ItineraryService.saveItineraryDay';
import saveActivity from '@salesforce/apex/ItineraryService.saveActivity';
import reorderActivities from '@salesforce/apex/ItineraryService.reorderActivities';
import deleteActivity from '@salesforce/apex/ItineraryService.deleteActivity';

export default class ItineraryBuilder extends LightningElement {
    @api recordId;
    @api tripId;

    board = { days: [], suggestedActivities: [], totalEstimatedCost: 0 };
    wiredResult;
    isLoading = true;
    isBusy = false;
    errorMessage = '';
    isEditable = true;

    isActivityModalOpen = false;
    activityForm = {};

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    @wire(getTripItinerary, { tripId: '$effectiveTripId' })
    wiredBoard(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.board = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = result.error?.body?.message || 'Unable to load itinerary.';
        }
    }

    get days() {
        return this.board?.days || [];
    }

    get hasDays() {
        return this.days.length > 0;
    }

    get suggestedActivities() {
        return this.board?.suggestedActivities || [];
    }

    get hasSuggestions() {
        return this.suggestedActivities.length > 0;
    }

    get totalEstimatedCost() {
        return this.board?.totalEstimatedCost || 0;
    }

    get activityModalTitle() {
        return this.activityForm?.id ? 'Edit Activity' : 'Add Activity';
    }

    get categoryOptions() {
        return ['Sightseeing', 'Dining', 'Adventure', 'Transit', 'Accommodation', 'Shopping', 'Cultural', 'Wellness', 'Other'].map(
            (v) => ({ label: v, value: v })
        );
    }

    get statusOptions() {
        return ['Planned', 'Confirmed', 'Completed', 'Skipped', 'Cancelled'].map((v) => ({ label: v, value: v }));
    }

    async handleGenerateDays() {
        if (!this.effectiveTripId) return;
        this.isBusy = true;
        try {
            await ensureItineraryDays({ tripId: this.effectiveTripId });
            await refreshApex(this.wiredResult);
            this.showToast('Itinerary Days Ready', 'Trip days generated from your Start and End dates.', 'success');
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleAddDay() {
        if (!this.effectiveTripId) return;
        this.isBusy = true;
        try {
            const nextDay = this.days.length + 1;
            const lastDateStr = this.days.length
                ? this.days[this.days.length - 1].itinerary.Itinerary_Date__c
                : this.board?.trip?.Start_Date__c;
            const nextDate = lastDateStr ? new Date(lastDateStr) : new Date();
            if (this.days.length) {
                nextDate.setDate(nextDate.getDate() + 1);
            }
            await saveItineraryDay({
                itineraryRecord: {
                    Trip__c: this.effectiveTripId,
                    Day_Number__c: nextDay,
                    Itinerary_Date__c: nextDate.toISOString().slice(0, 10),
                    Name: `Day ${nextDay}`,
                    Title__c: `Day ${nextDay} Plan`,
                },
            });
            await refreshApex(this.wiredResult);
            this.showToast('Day Added', `Day ${nextDay} added to itinerary.`, 'success');
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    handleOpenNewActivity(event) {
        const { itineraryId, activityDate } = event.detail;
        const dayObj = this.days.find((d) => d.itinerary.Id === itineraryId);
        const nextSeq = (dayObj?.activities?.length || 0) + 1;
        this.activityForm = {
            itineraryId,
            tripId: this.effectiveTripId,
            name: '',
            category: 'Sightseeing',
            activityDate,
            startTime: '09:00',
            endTime: '11:00',
            sequenceOrder: nextSeq,
            locationName: '',
            estimatedCost: 0,
            status: 'Planned',
            isAlternative: false,
            description: '',
        };
        this.isActivityModalOpen = true;
    }

    handleOpenEditActivity(event) {
        const actId = event.detail.activityId;
        let found = null;
        for (const d of this.days) {
            found = (d.activities || []).find((a) => a.id === actId);
            if (found) break;
        }
        if (!found) return;
        this.activityForm = {
            id: found.id,
            itineraryId: found.itineraryId,
            tripId: found.tripId,
            name: found.name,
            category: found.category,
            activityDate: found.activityDate,
            startTime: found.startTimeText || '',
            endTime: found.endTimeText || '',
            sequenceOrder: found.sequenceOrder,
            locationName: found.locationName || '',
            estimatedCost: found.estimatedCost || 0,
            status: found.status,
            isAlternative: found.isAlternative,
            description: found.description || '',
        };
        this.isActivityModalOpen = true;
    }

    handleCloseActivityModal() {
        this.isActivityModalOpen = false;
    }

    handleFormChange(event) {
        const field = event.currentTarget.dataset.field;
        this.activityForm = { ...this.activityForm, [field]: event.detail.value ?? event.target.value };
    }

    handleNumberChange(event) {
        const field = event.currentTarget.dataset.field;
        const val = event.detail.value ?? event.target.value;
        this.activityForm = { ...this.activityForm, [field]: val !== '' && val !== null ? Number(val) : 0 };
    }

    handleCheckboxChange(event) {
        const field = event.currentTarget.dataset.field;
        this.activityForm = { ...this.activityForm, [field]: event.target.checked };
    }

    async handleSaveActivity() {
        if (!this.activityForm.name) {
            this.showToast('Missing Name', 'Activity Name is required.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            await saveActivity({ input: this.activityForm });
            this.isActivityModalOpen = false;
            await refreshApex(this.wiredResult);
            this.showToast('Activity Saved', `"${this.activityForm.name}" updated.`, 'success');
        } catch (err) {
            this.showToast('Save Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleQuickAddSuggestion(event) {
        if (!this.days.length) {
            this.showToast('No Itinerary Days', 'Generate trip days first before adding activities.', 'warning');
            return;
        }
        const name = event.currentTarget.dataset.name;
        const isAlternative = event.currentTarget.dataset.alt === 'true';
        const firstDay = this.days[0];
        this.isBusy = true;
        try {
            await saveActivity({
                input: {
                    itineraryId: firstDay.itinerary.Id,
                    tripId: this.effectiveTripId,
                    name,
                    category: 'Sightseeing',
                    activityDate: firstDay.itinerary.Itinerary_Date__c,
                    sequenceOrder: (firstDay.activities?.length || 0) + 1,
                    estimatedCost: 500,
                    status: 'Planned',
                    isAlternative,
                },
            });
            await refreshApex(this.wiredResult);
            this.showToast('Activity Added', `"${name}" added to Day 1.`, 'success');
        } catch (err) {
            this.showToast('Add Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleMoveActivity(event) {
        const { itineraryId, activityId, direction } = event.detail;
        const dayObj = this.days.find((d) => d.itinerary.Id === itineraryId);
        if (!dayObj) return;
        const ids = dayObj.activities.map((a) => a.id);
        const idx = ids.indexOf(activityId);
        const targetIdx = direction === 'up' ? idx - 1 : idx + 1;
        if (idx < 0 || targetIdx < 0 || targetIdx >= ids.length) return;
        [ids[idx], ids[targetIdx]] = [ids[targetIdx], ids[idx]];

        this.isBusy = true;
        try {
            await reorderActivities({ orderedActivityIds: ids });
            await refreshApex(this.wiredResult);
        } catch (err) {
            this.showToast('Reorder Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleDeleteActivity(event) {
        const { activityId, activityName } = event.detail;
        const ok = await LightningConfirm.open({
            message: `Remove "${activityName}" from this itinerary?`,
            variant: 'header',
            label: 'Confirm Activity Removal',
            theme: 'warning',
        });
        if (!ok) return;

        this.isBusy = true;
        try {
            await deleteActivity({ activityId });
            await refreshApex(this.wiredResult);
            this.showToast('Activity Removed', `"${activityName}" deleted.`, 'info');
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
