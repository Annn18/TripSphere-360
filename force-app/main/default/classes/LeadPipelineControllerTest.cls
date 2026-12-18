@IsTest
private class LeadPipelineControllerTest {
    private static final String TEST_USERNAME = 'salesrep.crmhub@example.com';

    @TestSetup
    static void setupSalesUser() {
        Profile standardProfile = [
            SELECT Id
            FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];

        String uniqueKey = String.valueOf(DateTime.now().getTime());
        User u = new User(
            FirstName = 'Sales',
            LastName = 'Rep',
            Email = 'salesrep' + uniqueKey + '@example.com',
            Username = uniqueKey + '.' + TEST_USERNAME,
            Alias = 'srep',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = standardProfile.Id
        );
        insert u;

        PermissionSet ps = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'CRM_Sales_Manager'
            LIMIT 1
        ];
        insert new PermissionSetAssignment(
            AssigneeId = u.Id,
            PermissionSetId = ps.Id
        );
    }

    private static User getSalesUser() {
        return [
            SELECT Id
            FROM User
            WHERE Username LIKE :('%.' + TEST_USERNAME)
            LIMIT 1
        ];
    }

    @IsTest
    static void testPipelineCrudAndFiltering() {
        User salesUser = getSalesUser();

        System.runAs(salesUser) {
            Test.startTest();
            Id hotId = LeadPipelineController.createLeadRecord(
                'Priya',
                'Sharma',
                'Vertex AI Labs',
                'CTO',
                'priya@vertex.example.com',
                '555-0199',
                'Hot',
                75000,
                Date.today()
            );
            Id coldId = LeadPipelineController.createLeadRecord(
                'Alex',
                'Kim',
                'Northwind Trade',
                null,
                null,
                null,
                'Cold',
                5000,
                Date.today().addDays(5)
            );

            LeadPipelineController.PipelineSummary allSummary = LeadPipelineController.getPipelineSummary(
                null,
                'ALL',
                'ALL'
            );
            System.assertEquals(2, allSummary.totalLeads);
            System.assertEquals(1, allSummary.hotLeads);
            System.assertEquals(1, allSummary.coldLeads);
            System.assertEquals(80000, allSummary.totalPipelineBudget);
            System.assertEquals(1, allSummary.followUpsDueCount);
            System.assert(!allSummary.statusOptions.isEmpty());

            LeadPipelineController.PipelineSummary filtered = LeadPipelineController.getPipelineSummary(
                'Vertex',
                'ALL',
                'Hot'
            );
            System.assertEquals(1, filtered.leads.size());
            System.assertEquals(hotId, filtered.leads[0].id);

            Id followUpId = LeadPipelineController.logFollowUp(
                hotId,
                'Demo',
                'Qualified',
                Date.today().addDays(1),
                'Demo completed with executive sponsor',
                false
            );
            System.assertNotEquals(null, followUpId);

            LeadPipelineController.toggleFollowUpComplete(followUpId, true);

            String nextStatus = allSummary.statusOptions.size() > 1
                ? allSummary.statusOptions[1].value
                : allSummary.statusOptions[0].value;
            LeadPipelineController.updateLeadStage(hotId, nextStatus);

            LeadPipelineController.LeadDetailResult details = LeadPipelineController.getLeadDetails(hotId);
            System.assertEquals(1, details.followUps.size());
            System.assertEquals(true, details.followUps[0].completed);
            System.assertEquals(nextStatus, details.lead.status);
            Test.stopTest();
        }
    }

    @IsTest
    static void testValidationExceptions() {
        User salesUser = getSalesUser();

        System.runAs(salesUser) {
            Boolean threwForMissingLastName = false;
            try {
                LeadPipelineController.createLeadRecord(
                    'No',
                    '',
                    'Acme',
                    null,
                    null,
                    null,
                    null,
                    null,
                    null
                );
            } catch (AuraHandledException ex) {
                threwForMissingLastName = true;
            }
            System.assert(threwForMissingLastName, 'Expected exception for blank last name');

            Boolean threwForMissingLeadId = false;
            try {
                LeadPipelineController.getLeadDetails(null);
            } catch (AuraHandledException ex) {
                threwForMissingLeadId = true;
            }
            System.assert(threwForMissingLeadId, 'Expected exception for null leadId');
        }
    }
}
