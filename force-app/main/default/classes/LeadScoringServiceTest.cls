@IsTest
private class LeadScoringServiceTest {
    @IsTest
    static void testLeadScoringOnInsertAndUpdate() {
        Lead hotLead = new Lead(
            FirstName = 'Aarav',
            LastName = 'Mehta',
            Company = 'Acme Cloud',
            Title = 'VP Sales',
            Email = 'aarav@acme.example.com',
            Phone = '555-0101',
            Rating = 'Hot',
            Estimated_Budget__c = 60000
        );

        Lead coldLead = new Lead(
            LastName = 'Minimal',
            Company = 'Solo Corp'
        );

        Test.startTest();
        insert new List<Lead>{ hotLead, coldLead };
        Test.stopTest();

        Map<Id, Lead> insertedMap = new Map<Id, Lead>([
            SELECT Id, Lead_Score__c, Priority_Tier__c
            FROM Lead
            WHERE Id IN :new Set<Id>{ hotLead.Id, coldLead.Id }
        ]);

        // Hot lead: 15+10+10+5 + 25 (Hot) + 20 (>=50k) = 85
        System.assertEquals(85, insertedMap.get(hotLead.Id).Lead_Score__c);
        System.assertEquals('Hot', insertedMap.get(hotLead.Id).Priority_Tier__c);

        // Cold lead: 10 (Company) = 10
        System.assertEquals(10, insertedMap.get(coldLead.Id).Lead_Score__c);
        System.assertEquals('Cold', insertedMap.get(coldLead.Id).Priority_Tier__c);

        // Update coldLead to Warm tier
        coldLead.Email = 'minimal@solo.example.com';
        coldLead.Rating = 'Warm';
        coldLead.Estimated_Budget__c = 15000;
        update coldLead;

        Lead updatedCold = [
            SELECT Lead_Score__c, Priority_Tier__c
            FROM Lead
            WHERE Id = :coldLead.Id
        ];
        // 15 (Email) + 10 (Company) + 15 (Warm) + 12 (>=10k) = 52
        System.assertEquals(52, updatedCold.Lead_Score__c);
        System.assertEquals('Warm', updatedCold.Priority_Tier__c);
    }

    @IsTest
    static void testFollowUpTriggerRecalculatesScoreAndNextDate() {
        Lead ld = new Lead(
            LastName = 'Patel',
            Company = 'Nova Systems',
            Email = 'patel@nova.example.com',
            Rating = 'Warm',
            Estimated_Budget__c = 25000
        );
        insert ld;

        Date upcomingDate = Date.today().addDays(3);

        Test.startTest();
        Sales_Follow_Up__c completedFu = new Sales_Follow_Up__c(
            Lead__c = ld.Id,
            Follow_Up_Type__c = 'Demo',
            Outcome__c = 'Interested',
            Follow_Up_Date__c = Date.today(),
            Completed__c = true,
            Notes__c = 'Strong product fit'
        );
        Sales_Follow_Up__c scheduledFu = new Sales_Follow_Up__c(
            Lead__c = ld.Id,
            Follow_Up_Type__c = 'Call',
            Outcome__c = 'Scheduled',
            Follow_Up_Date__c = upcomingDate,
            Completed__c = false
        );
        insert new List<Sales_Follow_Up__c>{ completedFu, scheduledFu };

        Lead afterInsert = [
            SELECT Lead_Score__c, Priority_Tier__c, Next_Follow_Up_Date__c
            FROM Lead
            WHERE Id = :ld.Id
        ];
        // Base: 15 (Email) + 10 (Company) + 15 (Warm) + 12 (>=10k) = 52 + 10 (1 completed + 1 positive) = 62
        System.assertEquals(62, afterInsert.Lead_Score__c);
        System.assertEquals('Warm', afterInsert.Priority_Tier__c);
        System.assertEquals(upcomingDate, afterInsert.Next_Follow_Up_Date__c);

        delete completedFu;
        Test.stopTest();

        Lead afterDelete = [SELECT Lead_Score__c FROM Lead WHERE Id = :ld.Id];
        System.assertEquals(52, afterDelete.Lead_Score__c);
    }

    @IsTest
    static void testEdgeCasesNullSafety() {
        System.assertEquals(0, LeadScoringService.calculateScore(null, null, null));
        System.assertEquals('Cold', LeadScoringService.derivePriorityTier(null));
        System.assertEquals('Hot', LeadScoringService.derivePriorityTier(70));
        System.assertEquals('Warm', LeadScoringService.derivePriorityTier(40));
        LeadScoringService.applyScoring(null, null, null);
        LeadScoringService.recalculateLeadsFromFollowUps(new Set<Id>());
    }
}
