import { LightningElement, api, wire } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getGroupWorkspace from '@salesforce/apex/GroupTripService.getGroupWorkspace';
import addOrUpdateMember from '@salesforce/apex/GroupTripService.addOrUpdateMember';
import removeMember from '@salesforce/apex/GroupTripService.removeMember';
import voteForDestination from '@salesforce/apex/GroupTripService.voteForDestination';
import toggleActivityVote from '@salesforce/apex/GroupTripService.toggleActivityVote';

export default class GroupTripManager extends LightningElement {
    @api recordId;
    @api tripId;

    workspace;
    wiredResult;
    isLoading = true;
    isBusy = false;
    errorMessage = '';

    selectedDestinationVote = '';
    isInviteOpen = false;
    inviteForm = {};

    get effectiveTripId() {
        return this.tripId || this.recordId;
    }

    @wire(getGroupWorkspace, { tripId: '$effectiveTripId' })
    wiredWorkspace(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.workspace = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error);
        }
    }

    get hasData() {
        return Boolean(this.workspace);
    }

    get members() {
        return (this.workspace?.members || []).map((m) => ({
            ...m,
            displayName: m.Member_Name__c || m.User__r?.Name || m.Contact__r?.Name || m.Name,
            statusClass: `ts-status-pill ts-st--${(m.Invitation_Status__c || 'Invited').toLowerCase()}`,
        }));
    }

    get userOptions() {
        return [
            { label: 'External / Non-Salesforce Companion', value: '' },
            ...(this.workspace?.availableUsers || []).map((u) => ({
                label: `${u.Name} (${u.Email})`,
                value: u.Id,
            })),
        ];
    }

    get destinationOptions() {
        return (this.workspace?.candidateDestinations || []).map((d) => ({
            label: `${d.Name} (${d.City__c})`,
            value: d.Id,
        }));
    }

    get activities() {
        const uid = this.workspace?.currentUserId;
        return (this.workspace?.activities || []).map((a) => {
            const voted = uid && (a.Voted_By_User_Ids__c || '').includes(uid);
            return {
                ...a,
                voteLabel: `${a.Vote_Count__c || 0}`,
                voteVariant: voted ? 'brand' : 'neutral',
            };
        });
    }

    get roleOptions() {
        return ['Organizer', 'Co-Organizer', 'Participant', 'Viewer'].map((v) => ({ label: v, value: v }));
    }

    get statusOptions() {
        return ['Invited', 'Accepted', 'Declined', 'Removed'].map((v) => ({ label: v, value: v }));
    }

    handleOpenInvite() {
        this.inviteForm = {
            Trip__c: this.effectiveTripId,
            User__c: '',
            Member_Name__c: '',
            Member_Email__c: '',
            Role__c: 'Participant',
            Invitation_Status__c: 'Accepted',
        };
        this.isInviteOpen = true;
    }

    handleCloseInvite() {
        this.isInviteOpen = false;
    }

    handleUserPick(event) {
        const uid = event.detail.value;
        const user = (this.workspace?.availableUsers || []).find((u) => u.Id === uid);
        this.inviteForm = {
            ...this.inviteForm,
            User__c: uid,
            Member_Name__c: user ? user.Name : this.inviteForm.Member_Name__c,
            Member_Email__c: user ? user.Email : this.inviteForm.Member_Email__c,
        };
    }

    handleInviteChange(event) {
        const field = event.currentTarget.dataset.field;
        this.inviteForm = { ...this.inviteForm, [field]: event.detail.value ?? event.target.value };
    }

    async handleSaveInvite() {
        if (!this.inviteForm.Member_Name__c) {
            this.showToast('Missing Name', 'Member Name is required.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            const payload = { ...this.inviteForm };
            if (!payload.User__c) delete payload.User__c;
            await addOrUpdateMember({ memberRecord: payload });
            this.isInviteOpen = false;
            await refreshApex(this.wiredResult);
            this.showToast('Member Added', `${payload.Member_Name__c} added to trip.`, 'success');
        } catch (err) {
            this.showToast('Invite Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleRemoveMember(event) {
        const memberId = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;
        const ok = await LightningConfirm.open({
            message: `Remove "${name}" from this trip? Their shared access will be revoked.`,
            variant: 'header',
            label: 'Remove Trip Member',
            theme: 'warning',
        });
        if (!ok) return;

        this.isBusy = true;
        try {
            await removeMember({ memberId });
            await refreshApex(this.wiredResult);
            this.showToast('Member Removed', `${name} removed.`, 'info');
        } catch (err) {
            this.showToast('Remove Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    handleVoteDestChange(event) {
        this.selectedDestinationVote = event.detail.value;
    }

    async handleCastDestinationVote() {
        if (!this.selectedDestinationVote) {
            this.showToast('Select Destination', 'Choose a destination to vote for.', 'warning');
            return;
        }
        this.isBusy = true;
        try {
            await voteForDestination({ tripId: this.effectiveTripId, destinationId: this.selectedDestinationVote });
            await refreshApex(this.wiredResult);
            this.showToast('Vote Recorded', 'Your destination vote has been updated.', 'success');
        } catch (err) {
            this.showToast('Vote Failed', this.extractError(err), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleToggleActivityVote(event) {
        const activityId = event.currentTarget.dataset.id;
        try {
            await toggleActivityVote({ activityId });
            await refreshApex(this.wiredResult);
        } catch (err) {
            this.showToast('Vote Failed', this.extractError(err), 'error');
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(err) {
        return err?.body?.message || err?.message || 'Unexpected error.';
    }
}
