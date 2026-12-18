/**
 * @description Trigger handler for Trip__c.
 *              Resets budget alert flag when budget increases and enqueues
 *              group notifications when important trip details change.
 */
public with sharing class TripTriggerHandler extends TriggerHandler {
    protected override void beforeUpdate() {
        List<Trip__c> newTrips = (List<Trip__c>) Trigger.new;
        for (Trip__c t : newTrips) {
            if (t.Budget__c != null && (t.Actual_Expense__c == null || t.Actual_Expense__c <= t.Budget__c)) {
                t.Over_Budget_Alert_Sent__c = false;
            }
        }
    }

    protected override void afterUpdate() {
        List<Trip__c> newTrips = (List<Trip__c>) Trigger.new;
        Map<Id, Trip__c> oldMap = (Map<Id, Trip__c>) Trigger.oldMap;
        Map<Id, String> changeSummaries = new Map<Id, String>();

        for (Trip__c t : newTrips) {
            Trip__c oldT = oldMap.get(t.Id);
            List<String> changes = new List<String>();

            if (t.Status__c != oldT.Status__c) {
                changes.add('Status changed to ' + t.Status__c);
            }
            if (t.Start_Date__c != oldT.Start_Date__c || t.End_Date__c != oldT.End_Date__c) {
                changes.add('Dates updated (' + String.valueOf(t.Start_Date__c) + ' to ' + String.valueOf(t.End_Date__c) + ')');
            }
            if (t.Destination__c != oldT.Destination__c) {
                changes.add('Destination changed');
            }

            if (!changes.isEmpty()) {
                changeSummaries.put(t.Id, String.join(changes, '; '));
            }
        }

        if (!changeSummaries.isEmpty() && Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new TripChangeNotificationQueueable(changeSummaries));
        }
    }
}
