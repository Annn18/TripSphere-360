import { LightningElement, api } from 'lwc';

export default class ItineraryTimeline extends LightningElement {
    @api days = [];
    @api editable = false;

    get decoratedDays() {
        return (this.days || []).map((d) => {
            const acts = d.activities || [];
            const dayCost = acts.reduce(
                (sum, a) => sum + (!a.isAlternative && a.status !== 'Cancelled' ? Number(a.estimatedCost || 0) : 0),
                0
            );
            return {
                itinerary: d.itinerary,
                dayCost,
                activities: acts.map((a, idx) => ({
                    ...a,
                    timeLabel: a.startTimeText
                        ? a.endTimeText
                            ? `${a.startTimeText} - ${a.endTimeText}`
                            : a.startTimeText
                        : 'Flexible',
                    itemClass: a.isAlternative ? 'ts-act-item ts-act-item--alt' : 'ts-act-item',
                    isFirst: idx === 0,
                    isLast: idx === acts.length - 1,
                })),
            };
        });
    }

    handleAddActivity(event) {
        this.dispatchEvent(
            new CustomEvent('addactivity', {
                detail: {
                    itineraryId: event.currentTarget.dataset.dayId,
                    activityDate: event.currentTarget.dataset.dayDate,
                },
            })
        );
    }

    handleMove(event) {
        const { dayId, id, dir } = event.currentTarget.dataset;
        this.dispatchEvent(new CustomEvent('moveactivity', { detail: { itineraryId: dayId, activityId: id, direction: dir } }));
    }

    handleEdit(event) {
        this.dispatchEvent(new CustomEvent('editactivity', { detail: { activityId: event.currentTarget.dataset.id } }));
    }

    handleDelete(event) {
        this.dispatchEvent(
            new CustomEvent('deleteactivity', {
                detail: {
                    activityId: event.currentTarget.dataset.id,
                    activityName: event.currentTarget.dataset.name,
                },
            })
        );
    }
}
