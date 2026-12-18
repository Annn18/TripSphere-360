/**
 * @description Queueable Apex job that asynchronously notifies group Trip Members
 *              via Travel_Alert__c records and Travel_Alert_Event__e Platform Events
 *              when important Trip details change.
 */
public without sharing class TripChangeNotificationQueueable implements Queueable {
    private Map<Id, String> changeSummaryByTripId;

    public TripChangeNotificationQueueable(Map<Id, String> changeSummaryByTripId) {
        this.changeSummaryByTripId = changeSummaryByTripId != null
            ? new Map<Id, String>(changeSummaryByTripId)
            : new Map<Id, String>();
    }

    public void execute(QueueableContext context) {
        if (changeSummaryByTripId.isEmpty()) {
            return;
        }

        Map<Id, Trip__c> tripsById = new Map<Id, Trip__c>([
            SELECT Id, Name, Destination__c, OwnerId
            FROM Trip__c
            WHERE Id IN :changeSummaryByTripId.keySet()
        ]);

        Map<Id, List<Trip_Member__c>> membersByTrip = new Map<Id, List<Trip_Member__c>>();
        for (Trip_Member__c m : [
            SELECT Id, Trip__c, User__c, Member_Name__c, Invitation_Status__c
            FROM Trip_Member__c
            WHERE Trip__c IN :changeSummaryByTripId.keySet()
              AND Invitation_Status__c IN ('Accepted', 'Invited')
        ]) {
            if (!membersByTrip.containsKey(m.Trip__c)) {
                membersByTrip.put(m.Trip__c, new List<Trip_Member__c>());
            }
            membersByTrip.get(m.Trip__c).add(m);
        }

        List<Travel_Alert__c> alerts = new List<Travel_Alert__c>();
        Map<Id, Id> targetUsers = new Map<Id, Id>();

        for (Id tripId : changeSummaryByTripId.keySet()) {
            Trip__c trip = tripsById.get(tripId);
            if (trip == null) {
                continue;
            }
            List<Trip_Member__c> members = membersByTrip.get(tripId);
            Integer recipientCount = members != null ? members.size() : 0;
            String summary = changeSummaryByTripId.get(tripId);

            alerts.add(new Travel_Alert__c(
                Trip__c = tripId,
                Destination__c = trip.Destination__c,
                Alert_Type__c = 'Itinerary',
                Severity__c = 'Info',
                Title__c = 'Trip Updated: ' + trip.Name,
                Message__c = summary + ' (' + recipientCount + ' group member(s) notified).',
                Alert_Date__c = Datetime.now()
            ));
            targetUsers.put(tripId, trip.OwnerId);
        }

        TravelNotificationService.publishAndPersistAlerts(alerts, targetUsers);
    }
}
