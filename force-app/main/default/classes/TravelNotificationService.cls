/**
 * @description Publishes real-time Travel_Alert_Event__e Platform Events and persists
 *              Travel_Alert__c records for notifications across modules.
 */
public without sharing class TravelNotificationService {
    public static void publishAndPersistAlerts(List<Travel_Alert__c> alerts, Map<Id, Id> tripToUserMap) {
        if (alerts == null || alerts.isEmpty()) {
            return;
        }
        for (Travel_Alert__c a : alerts) {
            if (a.Alert_Date__c == null) {
                a.Alert_Date__c = Datetime.now();
            }
        }
        insert alerts;

        List<Travel_Alert_Event__e> events = new List<Travel_Alert_Event__e>();
        for (Travel_Alert__c a : alerts) {
            String msg = String.isNotBlank(a.Message__c) && a.Message__c.length() > 255
                ? a.Message__c.substring(0, 252) + '...'
                : a.Message__c;
            events.add(new Travel_Alert_Event__e(
                Trip_Id__c = a.Trip__c != null ? String.valueOf(a.Trip__c) : null,
                Alert_Type__c = a.Alert_Type__c,
                Severity__c = a.Severity__c,
                Title__c = a.Title__c,
                Message__c = msg,
                Target_User_Id__c = (tripToUserMap != null && a.Trip__c != null) ? String.valueOf(tripToUserMap.get(a.Trip__c)) : null
            ));
        }

        if (!events.isEmpty()) {
            EventBus.publish(events);
        }
    }

    public static void publishAlertEventsOnly(List<Travel_Alert_Event__e> events) {
        if (events != null && !events.isEmpty()) {
            EventBus.publish(events);
        }
    }
}
