/**
 * @description Trigger handler for Expense__c. Keeps Trip__c.Actual_Expense__c synchronized.
 */
public with sharing class ExpenseTriggerHandler extends TriggerHandler {
    protected override void afterInsert() {
        syncTrips((List<Expense__c>) Trigger.new, null);
    }

    protected override void afterUpdate() {
        syncTrips((List<Expense__c>) Trigger.new, (Map<Id, Expense__c>) Trigger.oldMap);
    }

    protected override void afterDelete() {
        syncTrips((List<Expense__c>) Trigger.old, null);
    }

    protected override void afterUndelete() {
        syncTrips((List<Expense__c>) Trigger.new, null);
    }

    private void syncTrips(List<Expense__c> records, Map<Id, Expense__c> oldMap) {
        Set<Id> tripIds = new Set<Id>();
        if (records != null) {
            for (Expense__c exp : records) {
                if (exp.Trip__c != null) {
                    tripIds.add(exp.Trip__c);
                }
                if (oldMap != null && oldMap.containsKey(exp.Id)) {
                    Expense__c oldExp = oldMap.get(exp.Id);
                    if (oldExp.Trip__c != null) {
                        tripIds.add(oldExp.Trip__c);
                    }
                }
            }
        }
        if (!tripIds.isEmpty()) {
            ExpenseCalculationService.recalculateTripTotals(tripIds);
        }
    }
}
