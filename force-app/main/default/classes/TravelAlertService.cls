/**
 * @description Service and LWC controller for TripSphere 360 Travel Alerts.
 */
public with sharing class TravelAlertService {
    @AuraEnabled(cacheable=true)
    public static List<Travel_Alert__c> getAlerts(Id tripId, Boolean unreadOnly) {
        List<String> conditions = new List<String>();
        if (tripId != null) {
            conditions.add('Trip__c = :tripId');
        }
        if (unreadOnly == true) {
            conditions.add('Is_Read__c = false');
        }
        String whereClause = conditions.isEmpty() ? '' : ' WHERE ' + String.join(conditions, ' AND ');
        String soql =
            'SELECT Id, Name, Trip__c, Trip__r.Name, Destination__c, Destination__r.Name, ' +
            'Alert_Type__c, Severity__c, Title__c, Message__c, Is_Read__c, Is_Demo_Data__c, Alert_Date__c ' +
            'FROM Travel_Alert__c' + whereClause +
            ' ORDER BY Is_Read__c ASC, Alert_Date__c DESC NULLS LAST, CreatedDate DESC LIMIT 50';

        List<Travel_Alert__c> alerts = Database.query(soql, AccessLevel.USER_MODE);
        return (List<Travel_Alert__c>) Security.stripInaccessible(AccessType.READABLE, alerts).getRecords();
    }

    @AuraEnabled
    public static void markAlertRead(Id alertId) {
        if (alertId == null) {
            throw new AuraHandledException('Alert ID is required.');
        }
        if (!Schema.sObjectType.Travel_Alert__c.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to update alerts.');
        }
        SObjectAccessDecision dec = Security.stripInaccessible(
            AccessType.UPDATABLE,
            new List<Travel_Alert__c>{ new Travel_Alert__c(Id = alertId, Is_Read__c = true) }
        );
        update as user dec.getRecords();
    }
}
