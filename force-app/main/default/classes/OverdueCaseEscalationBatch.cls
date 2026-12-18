/**
 * @description Batch Apex job that escalates overdue travel support Cases past Escalation_Due_Date__c.
 */
public without sharing class OverdueCaseEscalationBatch implements Database.Batchable<SObject>, Database.Stateful {
    public Integer escalatedCount = 0;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Datetime nowDt = Datetime.now();
        return Database.getQueryLocator([
            SELECT Id, CaseNumber, Subject, Priority, IsEscalated, Trip__c, OwnerId
            FROM Case
            WHERE (Trip__c != null OR Is_SOS_Urgent__c = true)
              AND IsClosed = false
              AND IsEscalated = false
              AND Escalation_Due_Date__c != null
              AND Escalation_Due_Date__c <= :nowDt
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Case> scope) {
        List<Case> updates = new List<Case>();
        List<Travel_Alert__c> alerts = new List<Travel_Alert__c>();
        Map<Id, Id> targetUsers = new Map<Id, Id>();

        for (Case c : scope) {
            updates.add(new Case(
                Id = c.Id,
                IsEscalated = true,
                Priority = 'High'
            ));
            if (c.Trip__c != null) {
                alerts.add(new Travel_Alert__c(
                    Trip__c = c.Trip__c,
                    Alert_Type__c = 'SOS',
                    Severity__c = 'High',
                    Title__c = 'Support Case Escalated: #' + c.CaseNumber,
                    Message__c = 'Overdue support case "' + c.Subject + '" has been escalated to High priority.',
                    Alert_Date__c = Datetime.now()
                ));
                targetUsers.put(c.Trip__c, c.OwnerId);
            }
        }

        if (!updates.isEmpty()) {
            update updates;
            escalatedCount += updates.size();
        }
        if (!alerts.isEmpty()) {
            TravelNotificationService.publishAndPersistAlerts(alerts, targetUsers);
        }
    }

    public void finish(Database.BatchableContext bc) {}
}
