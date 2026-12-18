/**
 * @description Batch Apex job sending upcoming trip reminder alerts for trips starting
 *              within 3 days, and transitioning past Confirmed bookings to Completed.
 */
public without sharing class UpcomingTripReminderBatch implements Database.Batchable<SObject>, Database.Stateful {
    public Integer remindersCreated = 0;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Date todayDate = Date.today();
        Date horizonDate = todayDate.addDays(3);
        return Database.getQueryLocator([
            SELECT Id, Name, Destination__c, Destination__r.Name, Start_Date__c, Status__c, OwnerId
            FROM Trip__c
            WHERE Start_Date__c >= :todayDate
              AND Start_Date__c <= :horizonDate
              AND Status__c IN ('Planning', 'Confirmed')
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Trip__c> scope) {
        Set<Id> tripIds = new Set<Id>();
        for (Trip__c t : scope) {
            tripIds.add(t.Id);
        }

        // Deduplicate reminders sent today
        Set<Id> alreadyRemindedToday = new Set<Id>();
        for (Travel_Alert__c existing : [
            SELECT Trip__c
            FROM Travel_Alert__c
            WHERE Trip__c IN :tripIds
              AND Alert_Type__c = 'Reminder'
              AND CreatedDate = TODAY
        ]) {
            alreadyRemindedToday.add(existing.Trip__c);
        }

        List<Travel_Alert__c> alerts = new List<Travel_Alert__c>();
        Map<Id, Id> targetUsers = new Map<Id, Id>();
        Date todayDate = Date.today();

        for (Trip__c t : scope) {
            if (alreadyRemindedToday.contains(t.Id)) {
                continue;
            }
            Integer daysAway = todayDate.daysBetween(t.Start_Date__c);
            String whenLabel = daysAway == 0 ? 'today' : ('in ' + daysAway + ' day(s)');
            alerts.add(new Travel_Alert__c(
                Trip__c = t.Id,
                Destination__c = t.Destination__c,
                Alert_Type__c = 'Reminder',
                Severity__c = 'Info',
                Title__c = 'Upcoming Trip Reminder: ' + t.Name,
                Message__c = 'Your trip starts ' + whenLabel + ' on ' + String.valueOf(t.Start_Date__c) + '. Review your itinerary, bookings, and travel wallet.',
                Alert_Date__c = Datetime.now()
            ));
            targetUsers.put(t.Id, t.OwnerId);
        }

        if (!alerts.isEmpty()) {
            TravelNotificationService.publishAndPersistAlerts(alerts, targetUsers);
            remindersCreated += alerts.size();
        }
    }

    public void finish(Database.BatchableContext bc) {
        // Auto-complete past Confirmed bookings whose Check-Out / Arrival has passed
        Datetime nowDt = Datetime.now();
        List<Booking__c> pastBookings = [
            SELECT Id, Status__c, Status_History__c
            FROM Booking__c
            WHERE Status__c = 'Confirmed'
              AND Check_Out_Date__c != null
              AND Check_Out_Date__c < :nowDt
            LIMIT 200
        ];
        if (!pastBookings.isEmpty()) {
            String stamp = nowDt.format('yyyy-MM-dd HH:mm');
            for (Booking__c b : pastBookings) {
                b.Status__c = 'Completed';
                String entry = '[' + stamp + '] Confirmed -> Completed (Auto-completed after check-out)';
                b.Status_History__c = String.isBlank(b.Status_History__c) ? entry : entry + '\n' + b.Status_History__c;
            }
            update pastBookings;
        }
    }
}
