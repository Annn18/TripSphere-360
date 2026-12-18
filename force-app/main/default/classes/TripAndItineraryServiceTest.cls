@IsTest
private class TripAndItineraryServiceTest {
    @IsTest
    static void testTripLifecycleItineraryBuilderAndQueueable() {
        User traveller = TripSphereTestDataFactory.createTestUser('TrvTrip', 'TripSphere_Traveller');
        Destination__c dest;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            dest = TripSphereTestDataFactory.createDestination('Rishikesh Hub', 'Rishikesh', 'Adventure', 2800);
        }

        System.runAs(traveller) {
            Trip__c draft = new Trip__c(
                Name = 'Rishikesh Rafting',
                Destination__c = dest.Id,
                Start_Date__c = Date.today().addDays(10),
                End_Date__c = Date.today().addDays(12),
                Budget__c = 20000,
                Number_of_Travellers__c = 2,
                Is_Group_Trip__c = true
            );

            Test.startTest();
            Trip__c saved = TripService.saveTrip(draft, true);
            Trip__c queried = [SELECT Id, Duration_Days__c, Status__c FROM Trip__c WHERE Id = :saved.Id];
            System.assertEquals(3, queried.Duration_Days__c, 'Flow should calculate 3 inclusive days.');

            // Update trip to trigger Queueable notification
            saved.Status__c = 'Confirmed';
            TripService.saveTrip(saved, false);

            ItineraryService.ItineraryBoardDTO board = ItineraryService.getTripItinerary(saved.Id);
            System.assertEquals(3, board.days.size(), '3 itinerary days should be auto-generated.');

            Id day1Id = board.days[0].itinerary.Id;
            ItineraryService.ActivityInput act1In = new ItineraryService.ActivityInput();
            act1In.itineraryId = day1Id;
            act1In.tripId = saved.Id;
            act1In.name = 'River Rafting';
            act1In.category = 'Adventure';
            act1In.startTime = '09:00';
            act1In.endTime = '12:00';
            act1In.estimatedCost = 2500;
            act1In.sequenceOrder = 1;
            ItineraryService.ActivityViewDTO act1 = ItineraryService.saveActivity(act1In);

            ItineraryService.ActivityInput act2In = new ItineraryService.ActivityInput();
            act2In.itineraryId = day1Id;
            act2In.tripId = saved.Id;
            act2In.name = 'Ganga Aarti';
            act2In.category = 'Cultural';
            act2In.startTime = '18:00';
            act2In.estimatedCost = 0;
            act2In.sequenceOrder = 2;
            ItineraryService.ActivityViewDTO act2 = ItineraryService.saveActivity(act2In);

            ItineraryService.reorderActivities(new List<Id>{ act2.id, act1.id });
            act1In.id = act1.id;
            act1In.name = 'River Rafting Premium';
            ItineraryService.saveActivity(act1In);
            Itinerary__c bonusDay = ItineraryService.saveItineraryDay(new Itinerary__c(
                Trip__c = saved.Id,
                Day_Number__c = 4,
                Itinerary_Date__c = Date.today().addDays(13),
                Name = 'Day 4',
                Title__c = 'Bonus Day'
            ));
            bonusDay.Title__c = 'Updated Bonus Day';
            ItineraryService.saveItineraryDay(bonusDay);
            ItineraryService.ensureItineraryDays(saved.Id);
            List<Destination__c> destPicker = TripService.getActiveDestinationsForPicker();
            System.assert(!destPicker.isEmpty());
            TriggerHandler.bypass('TripTriggerHandler');
            System.assertEquals(true, TriggerHandler.isBypassed('TripTriggerHandler'));
            TriggerHandler.clearBypass('TripTriggerHandler');
            List<Trip__c> upcoming = TripService.getTrips('Confirmed', 'Upcoming', 'Rishikesh');
            TripService.TripWorkspaceSummary ws = TripService.getTripWorkspace(saved.Id);
            ItineraryService.deleteActivity(act2.id);
            Trip__c cancelled = TripService.cancelTrip(saved.Id, 'Schedule change');
            Test.stopTest();

            System.assertEquals(1, upcoming.size(), 'Upcoming query should find the confirmed trip.');
            System.assertEquals(1, ws.members.size(), 'Creator should be added as Organizer Trip Member.');
            System.assertEquals('Cancelled', cancelled.Status__c, 'Trip should be marked Cancelled.');

            List<Travel_Alert__c> alerts = [SELECT Id, Alert_Type__c FROM Travel_Alert__c WHERE Trip__c = :saved.Id];
            System.assert(!alerts.isEmpty(), 'Queueable should create itinerary change alert.');
        }
    }

    @IsTest
    static void testBulkTripsAndNegativeDates() {
        User traveller = TripSphereTestDataFactory.createTestUser('TrvBulk', 'TripSphere_Traveller');
        Destination__c dest;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            dest = TripSphereTestDataFactory.createDestination('Goa Bulk', 'Panaji', 'Beaches', 4000);
        }

        System.runAs(traveller) {
            List<Trip__c> bulkTrips = new List<Trip__c>();
            for (Integer i = 0; i < 50; i++) {
                bulkTrips.add(new Trip__c(
                    Name = 'Bulk Trip ' + i,
                    Destination__c = dest.Id,
                    Status__c = 'Planning',
                    Start_Date__c = Date.today().addDays(5),
                    End_Date__c = Date.today().addDays(8),
                    Budget__c = 15000
                ));
            }

            Test.startTest();
            insert bulkTrips;
            Test.stopTest();

            List<Trip__c> checked = [SELECT Duration_Days__c FROM Trip__c WHERE Id IN :bulkTrips];
            System.assertEquals(4, checked[0].Duration_Days__c, 'Flow should bulk calculate duration.');

            Boolean invalidDateCaught = false;
            try {
                TripService.saveTrip(new Trip__c(
                    Name = 'Bad Dates',
                    Start_Date__c = Date.today().addDays(10),
                    End_Date__c = Date.today().addDays(5),
                    Budget__c = 5000
                ), false);
            } catch (AuraHandledException e) {
                invalidDateCaught = true;
            }
            System.assert(invalidDateCaught, 'End date before start date must fail.');

            // Exercise TripService Completed filter, populateTripDuration, ItineraryService update & null guards
            Trip__c durTrip = new Trip__c(Start_Date__c = Date.today(), End_Date__c = Date.today().addDays(2));
            TripService.populateTripDuration(new List<Trip__c>{ durTrip });
            System.assertEquals(3, durTrip.Duration_Days__c);

            List<Trip__c> completed = TripService.getTrips('All', 'Completed', '');
            System.assertNotEquals(null, completed);

            Integer guardHits = 0;
            try { TripService.getTripWorkspace(null); } catch (AuraHandledException e) { guardHits++; }
            try { TripService.saveTrip(null, false); } catch (AuraHandledException e) { guardHits++; }
            try { TripService.cancelTrip(null, ''); } catch (AuraHandledException e) { guardHits++; }
            try { ItineraryService.getTripItinerary(null); } catch (AuraHandledException e) { guardHits++; }
            try { ItineraryService.ensureItineraryDays(null); } catch (AuraHandledException e) { guardHits++; }
            try { ItineraryService.saveItineraryDay(null); } catch (AuraHandledException e) { guardHits++; }
            try { ItineraryService.saveActivity(null); } catch (AuraHandledException e) { guardHits++; }
            try { ItineraryService.deleteActivity(null); } catch (AuraHandledException e) { guardHits++; }
            try { BookingService.getBookingsForTrip(null); } catch (AuraHandledException e) { guardHits++; }
            try { BookingService.updateBookingStatus(null, null, null); } catch (AuraHandledException e) { guardHits++; }
            try { BookingService.deleteBooking(null); } catch (AuraHandledException e) { guardHits++; }
            System.assertEquals(11, guardHits, 'All service null guards must throw AuraHandledException.');

            // Exercise base TriggerHandler virtual hooks
            TriggerHandler th = new TriggerHandler();
            th.run();
        }
    }
}
