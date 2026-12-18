@IsTest
private class IntegrationsSupportAndAsyncTest {
    private class MockExternalCallout implements HttpCalloutMock {
        private Integer statusCode;
        private String mode;

        MockExternalCallout(Integer statusCode, String mode) {
            this.statusCode = statusCode;
            this.mode = mode;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(statusCode);
            if (statusCode != 200) {
                res.setBody('{"error":"service unavailable"}');
                return res;
            }
            if (mode == 'weather') {
                res.setBody(
                    '{"daily":{"time":["2026-12-10","2026-12-11"],"temperature_2m_max":[18.5,16.0],"temperature_2m_min":[6.0,4.5],"precipitation_probability_max":[20,75],"weathercode":[1,61]}}'
                );
            } else {
                res.setBody('{"routes":[{"distance":14500,"duration":1800}]}');
            }
            return res;
        }
    }

    @IsTest
    static void testWeatherAndRouteLiveAndFallbackCallouts() {
        User traveller = TripSphereTestDataFactory.createTestUser('TrvInt', 'TripSphere_Traveller');
        Destination__c dest;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            dest = TripSphereTestDataFactory.createDestination('Manali Map', 'Manali', 'Mountains', 3500);
        }

        System.runAs(traveller) {
            Trip__c trip = TripService.saveTrip(new Trip__c(
                Name = 'Manali Route & Weather',
                Destination__c = dest.Id,
                Start_Date__c = Date.today().addDays(1),
                End_Date__c = Date.today().addDays(3),
                Budget__c = 25000
            ), true);

            Itinerary__c day1 = [SELECT Id FROM Itinerary__c WHERE Trip__c = :trip.Id LIMIT 1];
            insert new List<Activity__c>{
                new Activity__c(Name = 'Stop A', Itinerary__c = day1.Id, Trip__c = trip.Id, Latitude__c = 32.24, Longitude__c = 77.18, Sequence_Order__c = 1),
                new Activity__c(Name = 'Stop B', Itinerary__c = day1.Id, Trip__c = trip.Id, Latitude__c = 32.45, Longitude__c = 77.35, Sequence_Order__c = 2),
                new Activity__c(Name = 'Stop C', Itinerary__c = day1.Id, Trip__c = trip.Id, Latitude__c = 32.25, Longitude__c = 77.19, Sequence_Order__c = 3)
            };

            Test.startTest();
            // 1. Live weather mock (read-only callout first, no DML before next callout)
            Test.setMock(HttpCalloutMock.class, new MockExternalCallout(200, 'weather'));
            WeatherIntegrationService.WeatherReportDTO liveWx = WeatherIntegrationService.getTripWeather(trip.Id, false);
            System.assertEquals(false, liveWx.isDemoData, 'Live weather mock should return non-demo forecast.');
            System.assertEquals(2, liveWx.dailyForecast.size());

            // 2. Live OSRM route mock
            Test.setMock(HttpCalloutMock.class, new MockExternalCallout(200, 'route'));
            RouteIntegrationService.RoutePlanDTO liveRoute = RouteIntegrationService.getJourneyPlan(trip.Id);
            System.assertEquals(false, liveRoute.isFallbackMode);
            System.assertEquals(14.5, liveRoute.currentDistanceKm);
            System.assertEquals(30, liveRoute.estimatedDurationMinutes);

            // 3. Weather API 500 -> Demo fallback
            Test.setMock(HttpCalloutMock.class, new MockExternalCallout(500, 'weather'));
            WeatherIntegrationService.WeatherReportDTO demoWx = WeatherIntegrationService.getTripWeather(trip.Id, false);
            System.assertEquals(true, demoWx.isDemoData, 'Failed API must clearly flag demo fallback.');

            // 4. OSRM failure -> Haversine fallback + applyOptimizedOrder + persist weather alert
            Test.setMock(HttpCalloutMock.class, new MockExternalCallout(500, 'route'));
            RouteIntegrationService.RoutePlanDTO fallbackRoute = RouteIntegrationService.getJourneyPlan(trip.Id);
            System.assertEquals(true, fallbackRoute.isFallbackMode);
            RouteIntegrationService.applyOptimizedOrder(fallbackRoute.optimizedActivityIds);
            WeatherIntegrationService.getTripWeather(trip.Id, true);
            Test.stopTest();
        }
    }

    @IsTest
    static void testSosWalletSupportCasesAndBatches() {
        User adminUser = TripSphereTestDataFactory.createTestUser('AdmSup', 'TripSphere_Admin');
        Destination__c dest;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            dest = TripSphereTestDataFactory.createDestination('Goa Support', 'Panaji', 'Beaches', 4000);
        }

        System.runAs(adminUser) {
            Trip__c trip = TripService.saveTrip(new Trip__c(
                Name = 'Upcoming Goa Trip',
                Destination__c = dest.Id,
                Status__c = 'Confirmed',
                Start_Date__c = Date.today().addDays(1),
                End_Date__c = Date.today().addDays(4),
                Budget__c = 25000
            ), false);

            // Past confirmed booking for auto-completion batch test
            Booking__c pastBk = new Booking__c(
                Trip__c = trip.Id,
                Booking_Type__c = 'Cab',
                Provider_Name__c = 'Goa Cabs',
                Status__c = 'Confirmed',
                Amount__c = 1200,
                Check_Out_Date__c = Datetime.now().addDays(-1)
            );
            insert pastBk;

            // Emergency contact + SOS Case
            Emergency_Contact__c ec = TravelSupportService.saveEmergencyContact(new Emergency_Contact__c(
                Trip__c = trip.Id,
                Name = 'Mom',
                Relationship__c = 'Parent',
                Phone__c = '9999988888',
                Is_Primary__c = true
            ));
            Case sosCase = TravelSupportService.raiseSosRequest(trip.Id, 'Medical Assistance', 'Need nearest clinic.');

            // Standard Support Case + overdue escalation setup
            Case supportCase = TravelSupportService.createSupportCase(new Case(
                Trip__c = trip.Id,
                Subject = 'Hotel Invoice Issue',
                Travel_Issue_Category__c = 'Booking Dispute',
                Priority = 'Medium',
                Description = 'Receipt mismatch.'
            ));
            update new Case(Id = supportCase.Id, Escalation_Due_Date__c = Datetime.now().addHours(-2));

            // Salesforce File in Travel Wallet
            ContentVersion cv = new ContentVersion(
                Title = 'FlightTicket',
                PathOnClient = 'FlightTicket.pdf',
                VersionData = Blob.valueOf('Sample PDF Data'),
                FirstPublishLocationId = trip.Id
            );
            insert cv;
            Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
            TravelSupportService.tagUploadedDocuments(new List<Id>{ docId }, 'Flight / Train Ticket');

            Test.startTest();
            TravelSupportService.SosWorkspaceDTO sosWs = TravelSupportService.getSosWorkspace(trip.Id);
            ec.Phone__c = '9888877777';
            TravelSupportService.saveEmergencyContact(ec);
            List<TravelSupportService.WalletDocumentDTO> docs = TravelSupportService.getTripDocuments(trip.Id);
            List<Case> openCases = TravelSupportService.getSupportCases(trip.Id, 'All');
            List<Case> allTravelCases = TravelSupportService.getSupportCases(null, 'New');
            TravelSupportService.updateCaseStatus(supportCase.Id, 'Working', true);

            Database.executeBatch(new UpcomingTripReminderBatch(), 50);
            Database.executeBatch(new OverdueCaseEscalationBatch(), 50);
            TripSphereScheduler.scheduleDaily('TripSphere Test Daily', '0 0 8 * * ?');

            TravelSupportService.deleteTripDocument(docId);
            TravelSupportService.deleteEmergencyContact(ec.Id);
            Test.stopTest();

            System.assertEquals(1, sosWs.contacts.size());
            System.assertEquals(1, docs.size());
            System.assertEquals('Flight / Train Ticket', docs[0].category);
            System.assertEquals(2, openCases.size());
            System.assertNotEquals(null, sosCase.Id);

            Booking__c completedBk = [SELECT Status__c FROM Booking__c WHERE Id = :pastBk.Id];
            System.assertEquals('Completed', completedBk.Status__c, 'Batch finish() should auto-complete past Confirmed booking.');

            Case escalatedCase = [SELECT IsEscalated, Priority FROM Case WHERE Id = :supportCase.Id];
            System.assertEquals(true, escalatedCase.IsEscalated, 'OverdueCaseEscalationBatch should escalate overdue case.');
            System.assertEquals('High', escalatedCase.Priority);

            Integer errHits = 0;
            try { WeatherIntegrationService.getTripWeather(null, false); } catch (AuraHandledException e) { errHits++; }
            try { RouteIntegrationService.getJourneyPlan(null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.getSosWorkspace(null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.saveEmergencyContact(null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.deleteEmergencyContact(null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.raiseSosRequest(null, null, null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.getTripDocuments(null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.deleteTripDocument(null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.createSupportCase(null); } catch (AuraHandledException e) { errHits++; }
            try { TravelSupportService.updateCaseStatus(null, null, null); } catch (AuraHandledException e) { errHits++; }
            try { TravelAlertService.markAlertRead(null); } catch (AuraHandledException e) { errHits++; }
            System.assertEquals(11, errHits);
            System.assertEquals(0, RouteIntegrationService.computeTotalHaversineKm(null));
            System.assertEquals(0, RouteIntegrationService.haversineKm(null, null, null, null));
            WeatherIntegrationService.buildDemoWeather('Beaches', 'Tropical', 'Beaches');
            TravelSupportService.tagUploadedDocuments(null, null);
        }
    }
}
