public with sharing class LeadPipelineController {
    @AuraEnabled(cacheable=true)
    public static PipelineSummary getPipelineSummary(
        String searchTerm,
        String statusFilter,
        String priorityFilter
    ) {
        PipelineSummary summary = new PipelineSummary();
        summary.statusOptions = getLeadStatusOptions();

        List<Lead> allLeads = [
            SELECT
                Id,
                Name,
                FirstName,
                LastName,
                Company,
                Title,
                Email,
                Phone,
                Status,
                Rating,
                Lead_Score__c,
                Priority_Tier__c,
                Estimated_Budget__c,
                Next_Follow_Up_Date__c,
                CreatedDate
            FROM Lead
            WHERE IsConverted = false
            WITH USER_MODE
            ORDER BY Lead_Score__c DESC NULLS LAST, CreatedDate DESC
            LIMIT 500
        ];

        Date today = Date.today();
        String normalizedSearch = String.isBlank(searchTerm)
            ? null
            : searchTerm.trim().toLowerCase();
        Boolean hasStatusFilter =
            String.isNotBlank(statusFilter) && statusFilter != 'ALL';
        Boolean hasPriorityFilter =
            String.isNotBlank(priorityFilter) && priorityFilter != 'ALL';

        for (Lead ld : allLeads) {
            summary.totalLeads++;
            String tier = String.isBlank(ld.Priority_Tier__c)
                ? 'Cold'
                : ld.Priority_Tier__c;
            if (tier == 'Hot') {
                summary.hotLeads++;
            } else if (tier == 'Warm') {
                summary.warmLeads++;
            } else {
                summary.coldLeads++;
            }

            if (ld.Estimated_Budget__c != null) {
                summary.totalPipelineBudget += ld.Estimated_Budget__c;
            }
            if (ld.Next_Follow_Up_Date__c != null && ld.Next_Follow_Up_Date__c <= today) {
                summary.followUpsDueCount++;
            }

            if (matchesFilters(ld, tier, normalizedSearch, hasStatusFilter, statusFilter, hasPriorityFilter, priorityFilter)) {
                summary.leads.add(new LeadSummaryRow(ld));
            }
        }

        return summary;
    }

    @AuraEnabled(cacheable=true)
    public static LeadDetailResult getLeadDetails(Id leadId) {
        if (leadId == null) {
            throw buildAuraException('Lead ID is required.');
        }

        List<Lead> leads = [
            SELECT
                Id,
                Name,
                Company,
                Title,
                Email,
                Phone,
                Status,
                Rating,
                Lead_Score__c,
                Priority_Tier__c,
                Estimated_Budget__c,
                Next_Follow_Up_Date__c
            FROM Lead
            WHERE Id = :leadId
            WITH USER_MODE
            LIMIT 1
        ];

        if (leads.isEmpty()) {
            throw buildAuraException('Lead record not found or inaccessible.');
        }

        LeadDetailResult result = new LeadDetailResult();
        result.lead = new LeadSummaryRow(leads[0]);

        for (Sales_Follow_Up__c fu : [
            SELECT
                Id,
                Name,
                Follow_Up_Type__c,
                Outcome__c,
                Follow_Up_Date__c,
                Completed__c,
                Notes__c
            FROM Sales_Follow_Up__c
            WHERE Lead__c = :leadId
            WITH USER_MODE
            ORDER BY Follow_Up_Date__c DESC NULLS LAST, CreatedDate DESC
            LIMIT 50
        ]) {
            result.followUps.add(new FollowUpRow(fu));
        }

        return result;
    }

    @AuraEnabled
    public static Id createLeadRecord(
        String firstName,
        String lastName,
        String company,
        String title,
        String email,
        String phone,
        String rating,
        Decimal estimatedBudget,
        Date nextFollowUpDate
    ) {
        if (String.isBlank(lastName)) {
            throw buildAuraException('Last Name is required.');
        }
        if (String.isBlank(company)) {
            throw buildAuraException('Company is required.');
        }

        Lead newLead = new Lead(
            FirstName = firstName,
            LastName = lastName.trim(),
            Company = company.trim(),
            Title = title,
            Email = email,
            Phone = phone,
            Rating = String.isBlank(rating) ? 'Warm' : rating,
            Estimated_Budget__c = estimatedBudget,
            Next_Follow_Up_Date__c = nextFollowUpDate
        );

        try {
            Database.insert(newLead, AccessLevel.USER_MODE);
            return newLead.Id;
        } catch (Exception ex) {
            throw buildAuraException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static void updateLeadStage(Id leadId, String newStatus) {
        if (leadId == null || String.isBlank(newStatus)) {
            throw buildAuraException('Lead ID and new status are required.');
        }

        Lead leadUpdate = new Lead(Id = leadId, Status = newStatus);
        try {
            Database.update(leadUpdate, AccessLevel.USER_MODE);
        } catch (Exception ex) {
            throw buildAuraException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static Id logFollowUp(
        Id leadId,
        String followUpType,
        String outcome,
        Date followUpDate,
        String notes,
        Boolean completed
    ) {
        if (leadId == null) {
            throw buildAuraException('Lead ID is required.');
        }

        Sales_Follow_Up__c fu = new Sales_Follow_Up__c(
            Lead__c = leadId,
            Follow_Up_Type__c = String.isBlank(followUpType) ? 'Call' : followUpType,
            Outcome__c = String.isBlank(outcome) ? 'Scheduled' : outcome,
            Follow_Up_Date__c = followUpDate == null ? Date.today() : followUpDate,
            Notes__c = notes,
            Completed__c = completed == null ? false : completed
        );

        try {
            Database.insert(fu, AccessLevel.USER_MODE);
            return fu.Id;
        } catch (Exception ex) {
            throw buildAuraException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static void toggleFollowUpComplete(Id followUpId, Boolean completed) {
        if (followUpId == null) {
            throw buildAuraException('Follow-Up ID is required.');
        }

        Sales_Follow_Up__c fu = new Sales_Follow_Up__c(
            Id = followUpId,
            Completed__c = completed == null ? false : completed
        );
        try {
            Database.update(fu, AccessLevel.USER_MODE);
        } catch (Exception ex) {
            throw buildAuraException(ex.getMessage());
        }
    }

    private static Boolean matchesFilters(
        Lead ld,
        String tier,
        String normalizedSearch,
        Boolean hasStatusFilter,
        String statusFilter,
        Boolean hasPriorityFilter,
        String priorityFilter
    ) {
        if (hasStatusFilter && ld.Status != statusFilter) {
            return false;
        }
        if (hasPriorityFilter && tier != priorityFilter) {
            return false;
        }
        if (normalizedSearch != null) {
            String haystack =
                (ld.Name == null ? '' : ld.Name.toLowerCase()) +
                ' ' +
                (ld.Company == null ? '' : ld.Company.toLowerCase()) +
                ' ' +
                (ld.Email == null ? '' : ld.Email.toLowerCase()) +
                ' ' +
                (ld.Title == null ? '' : ld.Title.toLowerCase());
            if (!haystack.contains(normalizedSearch)) {
                return false;
            }
        }
        return true;
    }

    private static List<PicklistOption> getLeadStatusOptions() {
        List<PicklistOption> options = new List<PicklistOption>();
        for (Schema.PicklistEntry entry : Lead.Status.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                options.add(new PicklistOption(entry.getLabel(), entry.getValue()));
            }
        }
        return options;
    }

    private static AuraHandledException buildAuraException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }

    public class PipelineSummary {
        @AuraEnabled public Integer totalLeads = 0;
        @AuraEnabled public Integer hotLeads = 0;
        @AuraEnabled public Integer warmLeads = 0;
        @AuraEnabled public Integer coldLeads = 0;
        @AuraEnabled public Decimal totalPipelineBudget = 0;
        @AuraEnabled public Integer followUpsDueCount = 0;
        @AuraEnabled public List<LeadSummaryRow> leads = new List<LeadSummaryRow>();
        @AuraEnabled public List<PicklistOption> statusOptions = new List<PicklistOption>();
    }

    public class LeadSummaryRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String company;
        @AuraEnabled public String title;
        @AuraEnabled public String email;
        @AuraEnabled public String phone;
        @AuraEnabled public String status;
        @AuraEnabled public String rating;
        @AuraEnabled public Decimal leadScore;
        @AuraEnabled public String priorityTier;
        @AuraEnabled public Decimal estimatedBudget;
        @AuraEnabled public Date nextFollowUpDate;

        public LeadSummaryRow(Lead ld) {
            this.id = ld.Id;
            this.name = ld.Name;
            this.company = ld.Company;
            this.title = ld.Title;
            this.email = ld.Email;
            this.phone = ld.Phone;
            this.status = ld.Status;
            this.rating = ld.Rating;
            this.leadScore = ld.Lead_Score__c == null ? 0 : ld.Lead_Score__c;
            this.priorityTier = String.isBlank(ld.Priority_Tier__c)
                ? 'Cold'
                : ld.Priority_Tier__c;
            this.estimatedBudget = ld.Estimated_Budget__c;
            this.nextFollowUpDate = ld.Next_Follow_Up_Date__c;
        }
    }

    public class LeadDetailResult {
        @AuraEnabled public LeadSummaryRow lead;
        @AuraEnabled public List<FollowUpRow> followUps = new List<FollowUpRow>();
    }

    public class FollowUpRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String followUpType;
        @AuraEnabled public String outcome;
        @AuraEnabled public Date followUpDate;
        @AuraEnabled public Boolean completed;
        @AuraEnabled public String notes;

        public FollowUpRow(Sales_Follow_Up__c fu) {
            this.id = fu.Id;
            this.name = fu.Name;
            this.followUpType = fu.Follow_Up_Type__c;
            this.outcome = fu.Outcome__c;
            this.followUpDate = fu.Follow_Up_Date__c;
            this.completed = fu.Completed__c;
            this.notes = fu.Notes__c;
        }
    }

    public class PicklistOption {
        @AuraEnabled public String label;
        @AuraEnabled public String value;

        public PicklistOption(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }
}
