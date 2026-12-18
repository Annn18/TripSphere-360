/**
 * @description Service and LWC controller for Trip lifecycle management.
 *              Handles trip creation, updates, cancellation, filtering, and initial organizer setup.
 */
public with sharing class TripService {
    public class TripWorkspaceSummary {
        @AuraEnabled public Trip__c trip;
        @AuraEnabled public List<Trip_Member__c> members;
        @AuraEnabled public List<Itinerary__c> itineraries;
        @AuraEnabled public List<Booking__c> bookings;
        @AuraEnabled public List<Expense__c> expenses;
        @AuraEnabled public List<Travel_Alert__c> alerts;
    }

    @AuraEnabled(cacheable=true)
    public static List<Trip__c> getTrips(String statusFilter, String timeframeFilter, String searchTerm) {
        List<String> conditions = new List<String>();

        if (String.isNotBlank(statusFilter) && statusFilter != 'All') {
            conditions.add('Status__c = :statusFilter');
        }

        Date todayDate = Date.today();
        if (timeframeFilter == 'Upcoming') {
            conditions.add('End_Date__c >= :todayDate AND Status__c != \'Cancelled\' AND Status__c != \'Completed\'');
        } else if (timeframeFilter == 'Completed') {
            conditions.add('(Status__c = \'Completed\' OR End_Date__c < :todayDate)');
        }

        if (String.isNotBlank(searchTerm)) {
            String likePattern = '%' + searchTerm.trim() + '%';
            conditions.add('(Name LIKE :likePattern OR Destination__r.Name LIKE :likePattern OR Destination__r.City__c LIKE :likePattern)');
        }

        String whereClause = conditions.isEmpty() ? '' : ' WHERE ' + String.join(conditions, ' AND ');
        String soql =
            'SELECT Id, Name, Destination__c, Destination__r.Name, Destination__r.City__c, Destination__r.Country__c, ' +
            'Destination__r.Latitude__c, Destination__r.Longitude__c, Destination__r.Emergency_Helpline__c, ' +
            'Travel_Package__c, Travel_Package__r.Name, Primary_Traveller__c, Primary_Traveller__r.Name, ' +
            'Status__c, Start_Date__c, End_Date__c, Duration_Days__c, Budget__c, Actual_Expense__c, ' +
            'Budget_Remaining__c, Budget_Utilization_Pct__c, Is_Over_Budget__c, Number_of_Travellers__c, ' +
            'Starting_Location__c, Travel_Preferences__c, Weather_Preference__c, Is_Group_Trip__c, Description__c ' +
            'FROM Trip__c' + whereClause + ' ORDER BY Start_Date__c ASC NULLS LAST, CreatedDate DESC LIMIT 100';

        List<Trip__c> trips = Database.query(soql, AccessLevel.USER_MODE);
        return (List<Trip__c>) Security.stripInaccessible(AccessType.READABLE, trips).getRecords();
    }

    @AuraEnabled(cacheable=true)
    public static TripWorkspaceSummary getTripWorkspace(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        List<Trip__c> trips = [
            SELECT Id, Name, Destination__c, Destination__r.Name, Destination__r.City__c, Destination__r.Country__c,
                   Destination__r.Latitude__c, Destination__r.Longitude__c, Destination__r.Recommended_Activities__c,
                   Destination__r.Emergency_Helpline__c, Destination__r.Emergency_Notes__c,
                   Travel_Package__c, Travel_Package__r.Name, Primary_Traveller__c, Primary_Traveller__r.Name,
                   Travel_Agent__c, Travel_Agent__r.Name, Status__c, Start_Date__c, End_Date__c,
                   Duration_Days__c, Budget__c, Actual_Expense__c, Total_Logged_Expenses__c,
                   Total_Confirmed_Bookings__c, Budget_Remaining__c, Budget_Utilization_Pct__c,
                   Is_Over_Budget__c, Number_of_Travellers__c, Starting_Location__c,
                   Travel_Preferences__c, Weather_Preference__c, Is_Group_Trip__c,
                   Cancellation_Reason__c, Description__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
        if (trips.isEmpty()) {
            throw new AuraHandledException('Trip not found or you do not have access to view it.');
        }

        TripWorkspaceSummary summary = new TripWorkspaceSummary();
        summary.trip = (Trip__c) Security.stripInaccessible(AccessType.READABLE, trips).getRecords()[0];

        summary.members = (List<Trip_Member__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, User__c, User__r.Name, Contact__c, Contact__r.Name,
                       Member_Name__c, Member_Email__c, Role__c, Invitation_Status__c,
                       Total_Paid__c, Net_Balance__c
                FROM Trip_Member__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY CreatedDate ASC
            ]
        ).getRecords();

        summary.itineraries = (List<Itinerary__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Day_Number__c, Itinerary_Date__c, Title__c, Daily_Budget__c, Estimated_Day_Cost__c, Summary__c
                FROM Itinerary__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Day_Number__c ASC
            ]
        ).getRecords();

        summary.bookings = (List<Booking__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Booking_Type__c, Provider_Name__c, Booking_Reference__c,
                       Status__c, Is_Simulated__c, Booking_Date__c, Check_In_Date__c,
                       Check_Out_Date__c, Amount__c, Confirmation_Notes__c
                FROM Booking__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Check_In_Date__c ASC NULLS LAST, CreatedDate DESC
            ]
        ).getRecords();

        summary.expenses = (List<Expense__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Category__c, Amount__c, Expense_Date__c, Split_Type__c,
                       Paid_By_Member__c, Paid_By_Member__r.Member_Name__c, Notes__c
                FROM Expense__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Expense_Date__c DESC, CreatedDate DESC
            ]
        ).getRecords();

        summary.alerts = (List<Travel_Alert__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Alert_Type__c, Severity__c, Title__c, Message__c, Is_Read__c, Is_Demo_Data__c, Alert_Date__c
                FROM Travel_Alert__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Alert_Date__c DESC NULLS LAST, CreatedDate DESC
                LIMIT 20
            ]
        ).getRecords();

        return summary;
    }

    @AuraEnabled(cacheable=true)
    public static List<Destination__c> getActiveDestinationsForPicker() {
        List<Destination__c> dests = [
            SELECT Id, Name, City__c, Country__c, Estimated_Daily_Cost__c, Ideal_Weather__c,
                   (SELECT Id, Name, Duration_Days__c, Base_Price__c FROM Travel_Packages__r WHERE Is_Active__c = true ORDER BY Base_Price__c ASC)
            FROM Destination__c
            WHERE Is_Active__c = true
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT 100
        ];
        return (List<Destination__c>) Security.stripInaccessible(AccessType.READABLE, dests).getRecords();
    }

    @AuraEnabled
    public static Trip__c saveTrip(Trip__c tripRecord, Boolean autoGenerateItinerary) {
        if (tripRecord == null) {
            throw new AuraHandledException('Trip data is required.');
        }
        if (tripRecord.Start_Date__c == null || tripRecord.End_Date__c == null) {
            throw new AuraHandledException('Start Date and End Date are required.');
        }
        if (tripRecord.End_Date__c < tripRecord.Start_Date__c) {
            throw new AuraHandledException('End Date cannot be earlier than Start Date.');
        }

        Boolean isNew = tripRecord.Id == null;
        if (tripRecord.Duration_Days__c == null) {
            tripRecord.Duration_Days__c = tripRecord.Start_Date__c.daysBetween(tripRecord.End_Date__c) + 1;
        }
        if (String.isBlank(tripRecord.Status__c)) {
            tripRecord.Status__c = 'Planning';
        }

        try {
            Trip__c savedTrip;
            if (isNew) {
                if (!Schema.sObjectType.Trip__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to create trips.');
                }
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.CREATABLE,
                    new List<Trip__c>{ tripRecord }
                );
                insert as user decision.getRecords();
                savedTrip = (Trip__c) decision.getRecords()[0];

                // Create Organizer Trip_Member__c for the creating user if Trip_Member__c is creatable
                if (Schema.sObjectType.Trip_Member__c.isCreateable()) {
                    User currentUser = [SELECT Id, Name, Email FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
                    Trip_Member__c organizer = new Trip_Member__c(
                        Trip__c = savedTrip.Id,
                        User__c = currentUser.Id,
                        Member_Name__c = currentUser.Name,
                        Member_Email__c = currentUser.Email,
                        Role__c = 'Organizer',
                        Invitation_Status__c = 'Accepted'
                    );
                    SObjectAccessDecision memberDec = Security.stripInaccessible(
                        AccessType.CREATABLE,
                        new List<Trip_Member__c>{ organizer }
                    );
                    insert as user memberDec.getRecords();
                }

                if (autoGenerateItinerary == true) {
                    ItineraryService.ensureItineraryDays(savedTrip.Id);
                }
            } else {
                if (!Schema.sObjectType.Trip__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update trips.');
                }
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.UPDATABLE,
                    new List<Trip__c>{ tripRecord }
                );
                update as user decision.getRecords();
                savedTrip = (Trip__c) decision.getRecords()[0];
            }
            return savedTrip;
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static Trip__c cancelTrip(Id tripId, String reason) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }
        if (!Schema.sObjectType.Trip__c.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to cancel trips.');
        }
        Trip__c toUpdate = new Trip__c(
            Id = tripId,
            Status__c = 'Cancelled',
            Cancellation_Reason__c = String.isNotBlank(reason) ? reason.trim() : 'Cancelled by user'
        );
        try {
            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.UPDATABLE,
                new List<Trip__c>{ toUpdate }
            );
            update as user decision.getRecords();
            return (Trip__c) decision.getRecords()[0];
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    /**
     * @description Calculates inclusive trip duration in days. Used by Trigger Handler / Flow helpers.
     */
    public static void populateTripDuration(List<Trip__c> trips) {
        for (Trip__c trip : trips) {
            if (trip.Start_Date__c != null && trip.End_Date__c != null && trip.End_Date__c >= trip.Start_Date__c) {
                trip.Duration_Days__c = trip.Start_Date__c.daysBetween(trip.End_Date__c) + 1;
            }
        }
    }
}
