import { LightningElement, api } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import recordSettlement from '@salesforce/apex/ExpenseCalculationService.recordSettlement';

export default class ExpenseSplitter extends LightningElement {
    @api tripId;
    @api balances = [];
    @api settlements = [];
    isBusy = false;

    get hasBalances() {
        return (this.balances || []).length > 0;
    }

    get hasSettlements() {
        return (this.settlements || []).length > 0;
    }

    get decoratedBalances() {
        return (this.balances || []).map((b) => {
            const net = Number(b.netBalance || 0);
            const absFormatted = Math.abs(net).toLocaleString('en-IN');
            let balanceLabel = 'Settled';
            let badgeClass = 'ts-bal-badge ts-bal--zero';
            if (net > 0.01) {
                balanceLabel = `+INR ${absFormatted} (Owed)`;
                badgeClass = 'ts-bal-badge ts-bal--pos';
            } else if (net < -0.01) {
                balanceLabel = `-INR ${absFormatted} (Owes)`;
                badgeClass = 'ts-bal-badge ts-bal--neg';
            }
            return {
                ...b,
                formattedPaid: Number(b.totalPaid || 0).toLocaleString('en-IN'),
                formattedShare: Number(b.totalShare || 0).toLocaleString('en-IN'),
                balanceLabel,
                badgeClass,
            };
        });
    }

    get decoratedSettlements() {
        return (this.settlements || []).map((s, idx) => ({
            ...s,
            key: `${s.fromMemberId}-${s.toMemberId}-${idx}`,
            formattedAmount: Number(s.amount || 0).toLocaleString('en-IN'),
        }));
    }

    async handleRecordSettlement(event) {
        const ds = event.currentTarget.dataset;
        const ok = await LightningConfirm.open({
            message: `Record simulated settlement of INR ${ds.amt} from ${ds.fromName} to ${ds.toName}?`,
            variant: 'header',
            label: 'Record Settlement Ledger Entry',
            theme: 'info',
        });
        if (!ok) return;

        this.isBusy = true;
        try {
            await recordSettlement({
                tripId: this.tripId,
                fromMemberId: ds.from,
                toMemberId: ds.to,
                amount: Number(ds.amt),
                paymentMethod: 'Simulated Record',
                notes: `${ds.fromName} settled INR ${ds.amt} to ${ds.toName}`,
            });
            this.dispatchEvent(new ShowToastEvent({ title: 'Settlement Recorded', message: 'Ledger updated.', variant: 'success' }));
            this.dispatchEvent(new CustomEvent('settled'));
        } catch (err) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Settlement Error',
                    message: err?.body?.message || err?.message || 'Unable to record settlement.',
                    variant: 'error',
                })
            );
        } finally {
            this.isBusy = false;
        }
    }
}
