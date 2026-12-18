public with sharing class LeadScoringService {
    private static final Set<String> POSITIVE_OUTCOMES = new Set<String>{
        'Interested',
        'Qualified'
    };

    private static Set<Id> activeRecalculationLeadIds = new Set<Id>();

    public static Boolean isRecalculatingLead(Id leadId) {
        return leadId != null && activeRecalculationLeadIds.contains(leadId);
    }

    public static Integer calculateScore(
        Lead leadRecord,
        Integer completedFollowUps,
        Integer positiveOutcomes
    ) {
        if (leadRecord == null) {
            return 0;
        }

        Integer score = 0;

        if (String.isNotBlank(leadRecord.Email)) {
            score += 15;
        }
        if (String.isNotBlank(leadRecord.Phone)) {
            score += 10;
        }
        if (String.isNotBlank(leadRecord.Company)) {
            score += 10;
        }
        if (String.isNotBlank(leadRecord.Title)) {
            score += 5;
        }

        if (leadRecord.Rating == 'Hot') {
            score += 25;
        } else if (leadRecord.Rating == 'Warm') {
            score += 15;
        } else if (leadRecord.Rating == 'Cold') {
            score += 5;
        }

        Decimal budget = leadRecord.Estimated_Budget__c;
        if (budget != null) {
            if (budget >= 50000) {
                score += 20;
            } else if (budget >= 10000) {
                score += 12;
            } else if (budget > 0) {
                score += 5;
            }
        }

        Integer completed = completedFollowUps == null ? 0 : Math.max(0, completedFollowUps);
        Integer positive = positiveOutcomes == null ? 0 : Math.max(0, positiveOutcomes);
        Integer engagementPoints = Math.min(15, (completed * 5) + (positive * 5));
        score += engagementPoints;

        return Math.min(100, Math.max(0, score));
    }

    public static String derivePriorityTier(Integer score) {
        Integer normalized = score == null ? 0 : score;
        if (normalized >= 70) {
            return 'Hot';
        }
        if (normalized >= 40) {
            return 'Warm';
        }
        return 'Cold';
    }

    public static void applyScoring(
        List<Lead> leads,
        Map<Id, Integer> completedByLead,
        Map<Id, Integer> positiveByLead
    ) {
        if (leads == null || leads.isEmpty()) {
            return;
        }

        for (Lead ld : leads) {
            Integer completed = (ld.Id != null && completedByLead != null && completedByLead.containsKey(ld.Id))
                ? completedByLead.get(ld.Id)
                : 0;
            Integer positive = (ld.Id != null && positiveByLead != null && positiveByLead.containsKey(ld.Id))
                ? positiveByLead.get(ld.Id)
                : 0;

            Integer score = calculateScore(ld, completed, positive);
            ld.Lead_Score__c = score;
            ld.Priority_Tier__c = derivePriorityTier(score);
        }
    }

    public static FollowUpMetrics loadFollowUpMetrics(Set<Id> leadIds) {
        FollowUpMetrics metrics = new FollowUpMetrics();
        if (leadIds == null || leadIds.isEmpty()) {
            return metrics;
        }

        Date today = Date.today();
        for (Sales_Follow_Up__c fu : [
            SELECT Id, Lead__c, Completed__c, Outcome__c, Follow_Up_Date__c
            FROM Sales_Follow_Up__c
            WHERE Lead__c IN :leadIds
        ]) {
            if (fu.Completed__c) {
                Integer prevCompleted = metrics.completedByLead.containsKey(fu.Lead__c)
                    ? metrics.completedByLead.get(fu.Lead__c)
                    : 0;
                metrics.completedByLead.put(fu.Lead__c, prevCompleted + 1);
            } else if (fu.Follow_Up_Date__c != null && fu.Follow_Up_Date__c >= today) {
                Date currentNext = metrics.nextFollowUpByLead.get(fu.Lead__c);
                if (currentNext == null || fu.Follow_Up_Date__c < currentNext) {
                    metrics.nextFollowUpByLead.put(fu.Lead__c, fu.Follow_Up_Date__c);
                }
            }

            if (POSITIVE_OUTCOMES.contains(fu.Outcome__c)) {
                Integer prevPositive = metrics.positiveByLead.containsKey(fu.Lead__c)
                    ? metrics.positiveByLead.get(fu.Lead__c)
                    : 0;
                metrics.positiveByLead.put(fu.Lead__c, prevPositive + 1);
            }
        }
        return metrics;
    }

    public static void recalculateLeadsFromFollowUps(Set<Id> leadIds) {
        if (leadIds == null || leadIds.isEmpty()) {
            return;
        }

        List<Lead> leadsToUpdate = [
            SELECT
                Id,
                Email,
                Phone,
                Company,
                Title,
                Rating,
                Estimated_Budget__c,
                Lead_Score__c,
                Priority_Tier__c,
                Next_Follow_Up_Date__c
            FROM Lead
            WHERE Id IN :leadIds AND IsConverted = false
        ];

        if (leadsToUpdate.isEmpty()) {
            return;
        }

        FollowUpMetrics metrics = loadFollowUpMetrics(leadIds);
        applyScoring(leadsToUpdate, metrics.completedByLead, metrics.positiveByLead);

        for (Lead ld : leadsToUpdate) {
            if (metrics.nextFollowUpByLead.containsKey(ld.Id)) {
                ld.Next_Follow_Up_Date__c = metrics.nextFollowUpByLead.get(ld.Id);
            }
        }

        activeRecalculationLeadIds.addAll(leadIds);
        try {
            update leadsToUpdate;
        } finally {
            activeRecalculationLeadIds.removeAll(leadIds);
        }
    }

    public class FollowUpMetrics {
        public Map<Id, Integer> completedByLead = new Map<Id, Integer>();
        public Map<Id, Integer> positiveByLead = new Map<Id, Integer>();
        public Map<Id, Date> nextFollowUpByLead = new Map<Id, Date>();
    }
}
