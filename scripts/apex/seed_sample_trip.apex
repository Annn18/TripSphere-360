// Idempotent sample Trip, Itinerary, Activity, Booking, Group Member, Expense, and Case seed script
List<Trip__c> existingTrips = [SELECT Id FROM Trip__c LIMIT 1];
if (!existingTrips.isEmpty()) {
    System.debug('Sample trips already exist.');
    return;
}

Map<String, Destination__c> destByCity = new Map<String, Destination__c>();
for (Destination__c d : [SELECT Id, Name, City__c FROM Destination__c]) {
    destByCity.put(d.City__c, d);
}

Destination__c manali = destByCity.get('Manali');
Destination__c goa = destByCity.get('Panaji');
if (manali == null) {
    System.debug('Run scripts/apex/seed_destinations.apex first.');
    return;
}

Trip__c manaliTrip = TripService.saveTrip(new Trip__c(
    Name = 'Himalayan Friends Expedition',
    Destination__c = manali.Id,
    Status__c = 'Confirmed',
    Start_Date__c = Date.today().addDays(10),
    End_Date__c = Date.today().addDays(13),
    Budget__c = 35000,
    Number_of_Travellers__c = 4,
    Starting_Location__c = 'New Delhi',
    Weather_Preference__c = 'Cool & Crisp',
    Is_Group_Trip__c = true,
    Description__c = '4-day group mountain retreat with Solang Valley paragliding, Old Manali trails, and shared expense splitting.'
), true);

Trip__c goaTrip = TripService.saveTrip(new Trip__c(
    Name = 'Goa Winter Coastal Escape',
    Destination__c = goa != null ? goa.Id : manali.Id,
    Status__c = 'Planning',
    Start_Date__c = Date.today().addDays(25),
    End_Date__c = Date.today().addDays(28),
    Budget__c = 28000,
    Number_of_Travellers__c = 2,
    Starting_Location__c = 'Mumbai',
    Weather_Preference__c = 'Warm & Sunny',
    Is_Group_Trip__c = false,
    Description__c = 'Relaxed beach escape covering Old Goa heritage and Palolem kayaking.'
), true);

// Add 3 additional friends to Manali group trip (Organizer already created by TripService.saveTrip)
Trip_Member__c mOrganizer = [SELECT Id FROM Trip_Member__c WHERE Trip__c = :manaliTrip.Id LIMIT 1];
Trip_Member__c mRiya = new Trip_Member__c(Trip__c = manaliTrip.Id, Member_Name__c = 'Riya Sharma', Member_Email__c = 'riya@example.com', Role__c = 'Co-Organizer', Invitation_Status__c = 'Accepted');
Trip_Member__c mKabir = new Trip_Member__c(Trip__c = manaliTrip.Id, Member_Name__c = 'Kabir Verma', Member_Email__c = 'kabir@example.com', Role__c = 'Participant', Invitation_Status__c = 'Accepted');
Trip_Member__c mAarav = new Trip_Member__c(Trip__c = manaliTrip.Id, Member_Name__c = 'Aarav Patel', Member_Email__c = 'aarav@example.com', Role__c = 'Participant', Invitation_Status__c = 'Accepted');
insert new List<Trip_Member__c>{ mRiya, mKabir, mAarav };

// Add activities with coordinates for Journey Optimizer
List<Itinerary__c> days = [SELECT Id, Day_Number__c, Itinerary_Date__c FROM Itinerary__c WHERE Trip__c = :manaliTrip.Id ORDER BY Day_Number__c ASC];
if (days.size() >= 2) {
    insert new List<Activity__c>{
        new Activity__c(
            Itinerary__c = days[0].Id, Trip__c = manaliTrip.Id, Name = 'Mall Road Arrival & Cafe Walk',
            Category__c = 'Dining', Activity_Date__c = days[0].Itinerary_Date__c, Sequence_Order__c = 1,
            Location_Name__c = 'Mall Road, Manali', Latitude__c = 32.2432, Longitude__c = 77.1892, Estimated_Cost__c = 1500, Status__c = 'Confirmed'
        ),
        new Activity__c(
            Itinerary__c = days[0].Id, Trip__c = manaliTrip.Id, Name = 'Hidimba Devi Temple Visit',
            Category__c = 'Cultural', Activity_Date__c = days[0].Itinerary_Date__c, Sequence_Order__c = 2,
            Location_Name__c = 'Dhungri Forest, Manali', Latitude__c = 32.2484, Longitude__c = 77.1807, Estimated_Cost__c = 300, Status__c = 'Planned'
        ),
        new Activity__c(
            Itinerary__c = days[1].Id, Trip__c = manaliTrip.Id, Name = 'Solang Valley Paragliding',
            Category__c = 'Adventure', Activity_Date__c = days[1].Itinerary_Date__c, Sequence_Order__c = 1,
            Location_Name__c = 'Solang Valley', Latitude__c = 32.3168, Longitude__c = 77.1574, Estimated_Cost__c = 3500, Status__c = 'Confirmed'
        )
    };
}

// Simulated Bookings
BookingService.saveBooking(new Booking__c(
    Trip__c = manaliTrip.Id, Booking_Type__c = 'Hotel', Provider_Name__c = 'Pinewood Alpine Resort',
    Status__c = 'Confirmed', Amount__c = 12000, Is_Simulated__c = true,
    Confirmation_Notes__c = '2 Deluxe Mountain View Rooms (Simulated Record)'
));
BookingService.saveBooking(new Booking__c(
    Trip__c = manaliTrip.Id, Booking_Type__c = 'Cab', Provider_Name__c = 'Himalayan Volvo & Cab Co.',
    Status__c = 'Pending', Amount__c = 6400, Is_Simulated__c = true
));

// INR 12,000 4-Friend Expense Split Demonstration
ExpenseCalculationService.ExpenseCreateRequest expReq = new ExpenseCalculationService.ExpenseCreateRequest();
expReq.tripId = manaliTrip.Id;
expReq.title = 'Pinewood Resort Group Stay';
expReq.category = 'Accommodation';
expReq.amount = 12000;
expReq.expenseDate = Date.today();
expReq.paidByMemberId = mOrganizer.Id;
expReq.splitType = 'Equal';
expReq.participantMemberIds = new List<Id>{ mOrganizer.Id, mRiya.Id, mKabir.Id, mAarav.Id };
ExpenseCalculationService.createExpenseWithSplit(expReq);

// Emergency Contact & Support Case
TravelSupportService.saveEmergencyContact(new Emergency_Contact__c(
    Trip__c = manaliTrip.Id, Name = 'Meera Raj (Emergency)', Relationship__c = 'Parent',
    Phone__c = '+91-9811100222', Is_Primary__c = true, Insurance_Policy_Number__c = 'TS-INS-90421'
));
TravelSupportService.createSupportCase(new Case(
    Trip__c = manaliTrip.Id, Subject = 'Early Check-In Request for Pinewood Resort',
    Travel_Issue_Category__c = 'Itinerary Change', Priority = 'Medium',
    Description = 'Requesting early check-in at 10:00 AM for 4 travellers.'
));

System.debug('Seeded sample trips, group members, activities, bookings, INR 12,000 expense split, emergency contact, and case.');
