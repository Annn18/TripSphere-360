@IsTest
private class DestinationServicesTest {
    @IsTest
    static void testExplorerSearchFiltersAndSave() {
        User adminUser = TripSphereTestDataFactory.createTestUser('AdmDest', 'TripSphere_Admin');

        System.runAs(adminUser) {
            Destination__c d1 = TripSphereTestDataFactory.createDestination('Manali Peak', 'Manali', 'Mountains', 3500);
            Destination__c d2 = TripSphereTestDataFactory.createDestination('Goa Coast', 'Panaji', 'Beaches', 4500);
            TripSphereTestDataFactory.createPackage(d1.Id, 4, 14000);

            Test.startTest();
            DestinationService.DestinationFilterOptions opts = DestinationService.getFilterOptions();
            List<Destination__c> mountains = DestinationService.searchDestinations('', 'Asia', 'Mountains', 'Winter', 20000, true);
            List<Destination__c> textSearch = DestinationService.searchDestinations('Goa', 'All', 'All', 'All', null, false);
            DestinationService.DestinationDetailDTO detail = DestinationService.getDestinationDetails(d1.Id);

            Destination__c created = DestinationService.saveDestination(new Destination__c(
                Name = 'Jaipur Fort',
                City__c = 'Jaipur',
                Country__c = 'India',
                Region__c = 'Asia',
                Category__c = 'Historical Places',
                Estimated_Daily_Cost__c = 3000,
                Estimated_Cost__c = 12000,
                Is_Active__c = true
            ));
            created.Best_Season__c = 'Winter';
            Destination__c updated = DestinationService.saveDestination(created);

            Travel_Package__c pkg = DestinationService.saveTravelPackage(new Travel_Package__c(
                Name = 'Jaipur Heritage 3D',
                Destination__c = updated.Id,
                Category__c = 'Historical Places',
                Duration_Days__c = 3,
                Base_Price__c = 9000,
                Is_Active__c = true
            ));
            Test.stopTest();

            System.assert(!opts.categories.isEmpty(), 'Picklist categories should be returned.');
            System.assertEquals(1, mountains.size(), 'Only Manali matches Mountains filter.');
            System.assertEquals(d2.Id, textSearch[0].Id, 'Goa should match search.');
            System.assertEquals(1, detail.packages.size(), 'Manali should return 1 active package.');
            System.assertNotEquals(null, pkg.Id, 'Package should be saved.');
        }
    }

    @IsTest
    static void testRecommendationMatchmakerScoringAndValidation() {
        User traveller = TripSphereTestDataFactory.createTestUser('TrvRec', 'TripSphere_Traveller');
        Destination__c d1;
        Destination__c d2;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            d1 = TripSphereTestDataFactory.createDestination('Manali Retreat', 'Manali', 'Mountains', 3000);
            d2 = TripSphereTestDataFactory.createDestination('Luxury Beach', 'Goa', 'Beaches', 12000);
            TripSphereTestDataFactory.createPackage(d1.Id, 4, 12000);
        }

        System.runAs(traveller) {
            DestinationRecommendationService.MatchmakerRequest req = new DestinationRecommendationService.MatchmakerRequest();
            req.startingLocation = 'Delhi';
            req.budget = 25000;
            req.durationDays = 4;
            req.travellerCount = 2;
            req.preferredCategory = 'Mountains';
            req.preferredWeather = 'Cool & Crisp';
            req.interests = new List<String>{ 'Trekking', 'Photography' };

            Test.startTest();
            List<DestinationRecommendationService.DestinationMatch> ranked =
                DestinationRecommendationService.recommendDestinations(req);
            DestinationRecommendationService.MatchmakerRequest budgetReq = new DestinationRecommendationService.MatchmakerRequest();
            budgetReq.budget = 14000;
            budgetReq.durationDays = 4;
            budgetReq.travellerCount = 1;
            budgetReq.preferredCategory = 'Budget Travel';
            budgetReq.preferredWeather = 'Mild';
            List<DestinationRecommendationService.DestinationMatch> budgetRanked =
                DestinationRecommendationService.recommendDestinations(budgetReq);
            Test.stopTest();

            System.assertEquals(2, ranked.size(), 'Both active destinations should be ranked.');
            System.assertEquals(2, budgetRanked.size(), 'Budget Travel fallback should rank all active destinations.');
            System.assertEquals(d1.Id, ranked[0].destination.Id, 'Manali should rank #1.');
            System.assert(ranked[0].suitabilityScore > ranked[1].suitabilityScore, 'Best match must score higher.');
            System.assert(ranked[0].engineType.contains('Rule-Based'), 'Engine label must stay transparent.');

            // Negative validation tests
            Boolean caughtNegative = false;
            try {
                req.durationDays = 0;
                DestinationRecommendationService.recommendDestinations(req);
            } catch (AuraHandledException e) {
                caughtNegative = true;
            }
            System.assert(caughtNegative, 'Zero duration should raise AuraHandledException.');
            Boolean caughtNegBudget = false;
            try {
                req.durationDays = 2;
                req.budget = -100;
                DestinationRecommendationService.recommendDestinations(req);
            } catch (AuraHandledException e) {
                caughtNegBudget = true;
            }
            System.assert(caughtNegBudget);
            Boolean caughtNullReq = false;
            try {
                DestinationRecommendationService.recommendDestinations(null);
            } catch (AuraHandledException e) {
                caughtNullReq = true;
            }
            System.assert(caughtNullReq);

            // Null input guard checks
            Boolean nullCaught = false;
            try {
                DestinationService.getDestinationDetails(null);
            } catch (AuraHandledException e) {
                nullCaught = true;
            }
            System.assert(nullCaught);
            Boolean nullSaveCaught = false;
            try {
                DestinationService.saveDestination(null);
            } catch (AuraHandledException e) {
                nullSaveCaught = true;
            }
            System.assert(nullSaveCaught);
            Boolean nullPkgCaught = false;
            try {
                DestinationService.saveTravelPackage(null);
            } catch (AuraHandledException e) {
                nullPkgCaught = true;
            }
            System.assert(nullPkgCaught);
        }
    }
}
