public with sharing class SalesFollowUpTriggerHandler {
    public static void handleAfterChange(
        List<Sales_Follow_Up__c> newList,
        List<Sales_Follow_Up__c> oldList
    ) {
        Set<Id> affectedLeadIds = new Set<Id>();

        if (newList != null) {
            for (Sales_Follow_Up__c fu : newList) {
                if (fu.Lead__c != null) {
                    affectedLeadIds.add(fu.Lead__c);
                }
            }
        }
        if (oldList != null) {
            for (Sales_Follow_Up__c fu : oldList) {
                if (fu.Lead__c != null) {
                    affectedLeadIds.add(fu.Lead__c);
                }
            }
        }

        if (!affectedLeadIds.isEmpty()) {
            LeadScoringService.recalculateLeadsFromFollowUps(affectedLeadIds);
        }
    }
}
