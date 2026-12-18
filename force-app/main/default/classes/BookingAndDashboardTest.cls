@IsTest
private class BookingAndDashboardTest {
    @IsTest
    static void testBookingLifecycleFlowAlertsAndDashboard() {
        User traveller = TripSphereTestDataFactory.createTestUser('TrvBk', 'TripSphere_Traveller');
        Destination__c dest;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            dest = TripSphereTestDataFactory.createDestination('Jaipur Royal', 'Jaipur', 'Historical Places', 3600);
        }

        System.runAs(traveller) {
            Trip__c trip = TripService.saveTrip(new Trip__c(
                Name = 'Jaipur Royal Trip',
                Destination__c = dest.Id,
                Status__c = 'Planning',
                Start_Date__c = Date.today().addDays(5),
                End_Date__c = Date.today().addDays(8),
                Budget__c = 30000,
                Number_of_Travellers__c = 2
            ), true);

            Test.startTest();
            Booking__c bk = BookingService.saveBooking(new Booking__c(
                Trip__c = trip.Id,
                Booking_Type__c = 'Hotel',
                Provider_Name__c = 'Heritage Haveli',
                Status__c = 'Pending',
                Amount__c = 8500
            ));
            System.assertEquals(true, bk.Is_Simulated__c, 'Booking must be flagged simulated by default.');

            Booking__c confirmed = BookingService.updateBookingStatus(bk.Id, 'Confirmed', 'Guest confirmed');
            System.assertNotEquals(null, confirmed.Booking_Reference__c, 'Confirmation reference must auto-generate.');
            System.assert(confirmed.Status_History__c.contains('Confirmed'), 'Status history should record transition.');

            // Update existing booking via saveBooking
            bk.Confirmation_Notes__c = 'Window room requested';
            bk.Status__c = 'Completed';
            BookingService.saveBooking(bk);

            // Add an expense so analytics covers expense aggregation branches
            Trip_Member__c orgMem = [SELECT Id FROM Trip_Member__c WHERE Trip__c = :trip.Id LIMIT 1];
            ExpenseCalculationService.ExpenseCreateRequest expReq = new ExpenseCalculationService.ExpenseCreateRequest();
            expReq.tripId = trip.Id;
            expReq.title = 'Local Cab';
            expReq.category = 'Transport';
            expReq.amount = 1500;
            expReq.paidByMemberId = orgMem.Id;
            expReq.splitType = 'Personal';
            ExpenseCalculationService.createExpenseWithSplit(expReq);

            Booking__c cancelled = BookingService.updateBookingStatus(bk.Id, 'Cancelled', 'Plan changed');
            System.assertEquals('Cancelled', cancelled.Status__c);

            List<Booking__c> tripBookings = BookingService.getBookingsForTrip(trip.Id);
            List<Booking__c> allBookings = BookingService.getAllBookings('Cancelled', 'Hotel');
            TripDashboardController.DashboardSummaryDTO dash = TripDashboardController.getHomeDashboard();
            TripDashboardController.AnalyticsDTO analytics = TripDashboardController.getTravelAnalytics();
            List<Travel_Alert__c> alerts = TravelAlertService.getAlerts(trip.Id, false);
            if (!alerts.isEmpty()) {
                TravelAlertService.markAlertRead(alerts[0].Id);
            }
            TravelNotificationService.publishAlertEventsOnly(new List<Travel_Alert_Event__e>{
                new Travel_Alert_Event__e(Trip_Id__c = String.valueOf(trip.Id), Alert_Type__c = 'System', Severity__c = 'Info', Title__c = 'Test Event', Message__c = 'OK')
            });
            BookingService.deleteBooking(bk.Id);
            Test.stopTest();

            System.assertEquals(1, tripBookings.size());
            System.assertEquals(1, allBookings.size());
            System.assertEquals(1, dash.totalTrips);
            System.assertEquals(1, analytics.totalTrips);
            System.assert(!alerts.isEmpty(), 'Booking status Flow should create Travel Alert notifications.');
        }
    }

    @IsTest
    static void testNegativeBookingValidation() {
        User traveller = TripSphereTestDataFactory.createTestUser('TrvBkNeg', 'TripSphere_Traveller');
        System.runAs(traveller) {
            Trip__c trip = TripSphereTestDataFactory.createTrip(null, 10000, Date.today().addDays(2), Date.today().addDays(4));
            Boolean caught = false;
            try {
                BookingService.saveBooking(new Booking__c(
                    Trip__c = trip.Id,
                    Booking_Type__c = 'Flight',
                    Provider_Name__c = 'Air Test',
                    Amount__c = -500
                ));
            } catch (AuraHandledException e) {
                caught = true;
            }
            System.assert(caught, 'Negative booking amount should be rejected.');
        }
    }
}
