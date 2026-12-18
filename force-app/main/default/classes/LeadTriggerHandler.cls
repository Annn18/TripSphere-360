public with sharing class LeadTriggerHandler {
    public static void handleBeforeInsert(List<Lead> newLeads) {
        LeadScoringService.applyScoring(
            newLeads,
            new Map<Id, Integer>(),
            new Map<Id, Integer>()
        );
    }

    public static void handleBeforeUpdate(List<Lead> newLeads, Map<Id, Lead> oldMap) {
        List<Lead> leadsToScore = new List<Lead>();
        Set<Id> leadIds = new Set<Id>();

        for (Lead ld : newLeads) {
            if (LeadScoringService.isRecalculatingLead(ld.Id)) {
                continue;
            }
            Lead oldLead = oldMap.get(ld.Id);
            if (hasScoringFieldChanged(ld, oldLead)) {
                leadsToScore.add(ld);
                leadIds.add(ld.Id);
            }
        }

        if (leadsToScore.isEmpty()) {
            return;
        }

        LeadScoringService.FollowUpMetrics metrics = LeadScoringService.loadFollowUpMetrics(leadIds);
        LeadScoringService.applyScoring(
            leadsToScore,
            metrics.completedByLead,
            metrics.positiveByLead
        );
    }

    private static Boolean hasScoringFieldChanged(Lead currentLead, Lead oldLead) {
        if (oldLead == null || currentLead.Lead_Score__c == null) {
            return true;
        }
        return currentLead.Email != oldLead.Email ||
            currentLead.Phone != oldLead.Phone ||
            currentLead.Company != oldLead.Company ||
            currentLead.Title != oldLead.Title ||
            currentLead.Rating != oldLead.Rating ||
            currentLead.Estimated_Budget__c != oldLead.Estimated_Budget__c;
    }
}
