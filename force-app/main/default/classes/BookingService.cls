/**
 * @description Service and LWC controller for TripSphere 360 Booking Management.
 *              Supports Hotel, Flight, Train, Bus, Cab, and Activities reservations.
 *              Bookings without a live external provider API are explicitly flagged
 *              as manually managed / simulated (Is_Simulated__c = true).
 */
public with sharing class BookingService {
    @AuraEnabled(cacheable=true)
    public static List<Booking__c> getBookingsForTrip(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }
        List<Booking__c> bookings = [
            SELECT Id, Name, Trip__c, Booking_Type__c, Provider_Name__c, Booking_Reference__c,
                   Status__c, Is_Simulated__c, Booking_Date__c, Check_In_Date__c, Check_Out_Date__c,
                   Amount__c, Traveller__c, Traveller__r.Name, Confirmation_Notes__c,
                   Cancellation_Reason__c, Status_History__c, CreatedDate
            FROM Booking__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
            ORDER BY Check_In_Date__c ASC NULLS LAST, CreatedDate DESC
        ];
        return (List<Booking__c>) Security.stripInaccessible(AccessType.READABLE, bookings).getRecords();
    }

    @AuraEnabled(cacheable=true)
    public static List<Booking__c> getAllBookings(String statusFilter, String typeFilter) {
        List<String> conditions = new List<String>();
        if (String.isNotBlank(statusFilter) && statusFilter != 'All') {
            conditions.add('Status__c = :statusFilter');
        }
        if (String.isNotBlank(typeFilter) && typeFilter != 'All') {
            conditions.add('Booking_Type__c = :typeFilter');
        }
        String whereClause = conditions.isEmpty() ? '' : ' WHERE ' + String.join(conditions, ' AND ');
        String soql =
            'SELECT Id, Name, Trip__c, Trip__r.Name, Booking_Type__c, Provider_Name__c, ' +
            'Booking_Reference__c, Status__c, Is_Simulated__c, Booking_Date__c, ' +
            'Check_In_Date__c, Check_Out_Date__c, Amount__c, Confirmation_Notes__c, Status_History__c ' +
            'FROM Booking__c' + whereClause + ' ORDER BY Check_In_Date__c ASC NULLS LAST, CreatedDate DESC LIMIT 100';

        List<Booking__c> bookings = Database.query(soql, AccessLevel.USER_MODE);
        return (List<Booking__c>) Security.stripInaccessible(AccessType.READABLE, bookings).getRecords();
    }

    @AuraEnabled
    public static Booking__c saveBooking(Booking__c bookingRecord) {
        if (bookingRecord == null || (bookingRecord.Id == null && bookingRecord.Trip__c == null)) {
            throw new AuraHandledException('Trip and Booking details are required.');
        }
        if (String.isBlank(bookingRecord.Provider_Name__c)) {
            throw new AuraHandledException('Provider Name is required.');
        }
        if (bookingRecord.Amount__c == null || bookingRecord.Amount__c < 0) {
            throw new AuraHandledException('Booking Amount must be zero or positive.');
        }

        Boolean isNew = bookingRecord.Id == null;
        if (bookingRecord.get('Is_Simulated__c') == null) {
            bookingRecord.Is_Simulated__c = true;
        }
        if (String.isBlank(bookingRecord.Status__c)) {
            bookingRecord.Status__c = 'Pending';
        }
        if (bookingRecord.Booking_Date__c == null) {
            bookingRecord.Booking_Date__c = Date.today();
        }
        if (bookingRecord.Status__c == 'Confirmed' && String.isBlank(bookingRecord.Booking_Reference__c)) {
            bookingRecord.Booking_Reference__c = generateReference(bookingRecord.Booking_Type__c);
        }

        String stamp = Datetime.now().format('yyyy-MM-dd HH:mm');
        String actor = UserInfo.getName();

        try {
            if (isNew) {
                if (!Schema.sObjectType.Booking__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to create bookings.');
                }
                bookingRecord.Status_History__c =
                    '[' + stamp + '] Created with status "' + bookingRecord.Status__c + '" by ' + actor +
                    (bookingRecord.Is_Simulated__c ? ' (Manually Managed / Simulated)' : '');
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.CREATABLE,
                    new List<Booking__c>{ bookingRecord }
                );
                insert as user dec.getRecords();
                return (Booking__c) dec.getRecords()[0];
            } else {
                if (!Schema.sObjectType.Booking__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update bookings.');
                }
                Booking__c existing = [
                    SELECT Id, Status__c, Status_History__c
                    FROM Booking__c
                    WHERE Id = :bookingRecord.Id
                    WITH USER_MODE
                    LIMIT 1
                ];
                if (existing.Status__c != bookingRecord.Status__c) {
                    String historyEntry =
                        '[' + stamp + '] Status changed: ' + existing.Status__c + ' -> ' +
                        bookingRecord.Status__c + ' by ' + actor;
                    bookingRecord.Status_History__c = String.isBlank(existing.Status_History__c)
                        ? historyEntry
                        : historyEntry + '\n' + existing.Status_History__c;
                }
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.UPDATABLE,
                    new List<Booking__c>{ bookingRecord }
                );
                update as user dec.getRecords();
                return (Booking__c) dec.getRecords()[0];
            }
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static Booking__c updateBookingStatus(Id bookingId, String newStatus, String reason) {
        if (bookingId == null || String.isBlank(newStatus)) {
            throw new AuraHandledException('Booking ID and target status are required.');
        }
        if (!Schema.sObjectType.Booking__c.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to update booking status.');
        }

        Booking__c existing = [
            SELECT Id, Booking_Type__c, Booking_Reference__c, Status__c, Status_History__c
            FROM Booking__c
            WHERE Id = :bookingId
            WITH USER_MODE
            LIMIT 1
        ];

        String stamp = Datetime.now().format('yyyy-MM-dd HH:mm');
        String historyEntry =
            '[' + stamp + '] ' + existing.Status__c + ' -> ' + newStatus + ' by ' + UserInfo.getName() +
            (String.isNotBlank(reason) ? ' (' + reason.trim() + ')' : '');

        Booking__c toUpdate = new Booking__c(
            Id = bookingId,
            Status__c = newStatus,
            Status_History__c = String.isBlank(existing.Status_History__c)
                ? historyEntry
                : historyEntry + '\n' + existing.Status_History__c
        );
        if (newStatus == 'Cancelled') {
            toUpdate.Cancellation_Reason__c = String.isNotBlank(reason) ? reason.trim() : 'Cancelled by user';
        }
        if (newStatus == 'Confirmed' && String.isBlank(existing.Booking_Reference__c)) {
            toUpdate.Booking_Reference__c = generateReference(existing.Booking_Type__c);
        }

        try {
            SObjectAccessDecision dec = Security.stripInaccessible(
                AccessType.UPDATABLE,
                new List<Booking__c>{ toUpdate }
            );
            update as user dec.getRecords();
            return (Booking__c) dec.getRecords()[0];
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static void deleteBooking(Id bookingId) {
        if (bookingId == null) {
            throw new AuraHandledException('Booking ID is required.');
        }
        if (!Schema.sObjectType.Booking__c.isDeletable()) {
            throw new AuraHandledException('You do not have permission to delete bookings.');
        }
        try {
            delete as user [SELECT Id FROM Booking__c WHERE Id = :bookingId WITH USER_MODE LIMIT 1];
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    private static String generateReference(String bookingType) {
        String prefix = String.isNotBlank(bookingType)
            ? bookingType.substring(0, Math.min(3, bookingType.length())).toUpperCase()
            : 'TRV';
        String suffix = String.valueOf(Math.abs(Crypto.getRandomInteger())).leftPad(6, '0').substring(0, 6);
        return 'TS-' + prefix + '-' + suffix;
    }
}
