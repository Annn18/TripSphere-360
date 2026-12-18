/**
 * @description Unified service for Travel SOS & Emergency Assistance,
 *              Digital Travel Wallet (Salesforce Files), and Travel Support CRM (Cases).
 */
public with sharing class TravelSupportService {
    public class SosWorkspaceDTO {
        @AuraEnabled public String destinationName;
        @AuraEnabled public String emergencyHelpline;
        @AuraEnabled public String emergencyNotes;
        @AuraEnabled public List<Emergency_Contact__c> contacts;
        @AuraEnabled public List<Case> sosCases;
    }

    public class WalletDocumentDTO {
        @AuraEnabled public Id contentDocumentId;
        @AuraEnabled public Id latestVersionId;
        @AuraEnabled public String title;
        @AuraEnabled public String fileExtension;
        @AuraEnabled public Integer contentSize;
        @AuraEnabled public String category;
        @AuraEnabled public Datetime createdDate;
    }

    @AuraEnabled(cacheable=true)
    public static SosWorkspaceDTO getSosWorkspace(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        List<Trip__c> trips = [
            SELECT Id, Destination__r.Name, Destination__r.Emergency_Helpline__c, Destination__r.Emergency_Notes__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
        if (trips.isEmpty()) {
            throw new AuraHandledException('Trip not found or inaccessible.');
        }
        Trip__c trip = trips[0];

        SosWorkspaceDTO dto = new SosWorkspaceDTO();
        dto.destinationName = trip.Destination__r != null ? trip.Destination__r.Name : 'Trip Destination';
        dto.emergencyHelpline = trip.Destination__r?.Emergency_Helpline__c;
        dto.emergencyNotes = trip.Destination__r?.Emergency_Notes__c;

        dto.contacts = (List<Emergency_Contact__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Trip__c, Relationship__c, Phone__c, Email__c,
                       Is_Primary__c, Insurance_Policy_Number__c, Medical_Notes__c
                FROM Emergency_Contact__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Is_Primary__c DESC, Name ASC
            ]
        ).getRecords();

        dto.sosCases = (List<Case>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, CaseNumber, Subject, Status, Priority, IsEscalated,
                       Escalation_Due_Date__c, Is_SOS_Urgent__c, CreatedDate
                FROM Case
                WHERE Trip__c = :tripId AND Is_SOS_Urgent__c = true
                WITH USER_MODE
                ORDER BY CreatedDate DESC
                LIMIT 10
            ]
        ).getRecords();

        return dto;
    }

    @AuraEnabled
    public static Emergency_Contact__c saveEmergencyContact(Emergency_Contact__c contactRecord) {
        if (contactRecord == null || String.isBlank(contactRecord.Name) || String.isBlank(contactRecord.Phone__c)) {
            throw new AuraHandledException('Contact Name and Phone are required.');
        }
        try {
            if (contactRecord.Id == null) {
                if (!Schema.sObjectType.Emergency_Contact__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to create emergency contacts.');
                }
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.CREATABLE,
                    new List<Emergency_Contact__c>{ contactRecord }
                );
                insert as user dec.getRecords();
                return (Emergency_Contact__c) dec.getRecords()[0];
            } else {
                if (!Schema.sObjectType.Emergency_Contact__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update emergency contacts.');
                }
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.UPDATABLE,
                    new List<Emergency_Contact__c>{ contactRecord }
                );
                update as user dec.getRecords();
                return (Emergency_Contact__c) dec.getRecords()[0];
            }
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static void deleteEmergencyContact(Id contactId) {
        if (contactId == null) {
            throw new AuraHandledException('Emergency Contact ID is required.');
        }
        if (!Schema.sObjectType.Emergency_Contact__c.isDeletable()) {
            throw new AuraHandledException('You do not have permission to delete emergency contacts.');
        }
        delete as user [SELECT Id FROM Emergency_Contact__c WHERE Id = :contactId WITH USER_MODE LIMIT 1];
    }

    @AuraEnabled
    public static Case raiseSosRequest(Id tripId, String category, String details) {
        if (tripId == null || String.isBlank(details)) {
            throw new AuraHandledException('Trip and emergency details are required.');
        }
        if (!Schema.sObjectType.Case.isCreateable()) {
            throw new AuraHandledException('You do not have permission to create SOS support cases.');
        }

        Trip__c trip = [SELECT Id, Name, Destination__c, OwnerId FROM Trip__c WHERE Id = :tripId WITH USER_MODE LIMIT 1];

        Case sosCase = new Case(
            Subject = 'URGENT SOS [' + (String.isNotBlank(category) ? category : 'Emergency') + '] - ' + trip.Name,
            Description = details.trim(),
            Status = 'New',
            Priority = 'High',
            Origin = 'Web',
            Trip__c = tripId,
            Travel_Issue_Category__c = 'Emergency SOS',
            Is_SOS_Urgent__c = true
        );
        SObjectAccessDecision dec = Security.stripInaccessible(AccessType.CREATABLE, new List<Case>{ sosCase });
        insert as user dec.getRecords();
        Case created = (Case) dec.getRecords()[0];

        TravelNotificationService.publishAndPersistAlerts(
            new List<Travel_Alert__c>{
                new Travel_Alert__c(
                    Trip__c = tripId,
                    Destination__c = trip.Destination__c,
                    Alert_Type__c = 'SOS',
                    Severity__c = 'Critical',
                    Title__c = 'SOS Assistance Raised: ' + (String.isNotBlank(category) ? category : 'Emergency'),
                    Message__c = details.trim(),
                    Alert_Date__c = Datetime.now()
                )
            },
            new Map<Id, Id>{ tripId => trip.OwnerId }
        );

        return created;
    }

    @AuraEnabled(cacheable=true)
    public static List<WalletDocumentDTO> getTripDocuments(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId,
                   ContentDocument.Title,
                   ContentDocument.FileExtension,
                   ContentDocument.ContentSize,
                   ContentDocument.Description,
                   ContentDocument.LatestPublishedVersionId,
                   ContentDocument.CreatedDate
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :tripId
            WITH USER_MODE
            ORDER BY ContentDocument.CreatedDate DESC
            LIMIT 50
        ];

        List<WalletDocumentDTO> docs = new List<WalletDocumentDTO>();
        for (ContentDocumentLink l : links) {
            WalletDocumentDTO d = new WalletDocumentDTO();
            d.contentDocumentId = l.ContentDocumentId;
            d.latestVersionId = l.ContentDocument.LatestPublishedVersionId;
            d.title = l.ContentDocument.Title;
            d.fileExtension = l.ContentDocument.FileExtension;
            d.contentSize = l.ContentDocument.ContentSize;
            d.category = String.isNotBlank(l.ContentDocument.Description) ? l.ContentDocument.Description : 'Travel Document';
            d.createdDate = l.ContentDocument.CreatedDate;
            docs.add(d);
        }
        return docs;
    }

    @AuraEnabled
    public static void tagUploadedDocuments(List<Id> contentDocumentIds, String category) {
        if (contentDocumentIds == null || contentDocumentIds.isEmpty() || String.isBlank(category)) {
            return;
        }
        if (!Schema.sObjectType.ContentDocument.isUpdateable()) {
            return;
        }
        List<ContentDocument> updates = new List<ContentDocument>();
        for (Id docId : contentDocumentIds) {
            updates.add(new ContentDocument(Id = docId, Description = category));
        }
        update as user updates;
    }

    @AuraEnabled
    public static void deleteTripDocument(Id contentDocumentId) {
        if (contentDocumentId == null) {
            throw new AuraHandledException('Document ID is required.');
        }
        if (!Schema.sObjectType.ContentDocument.isDeletable()) {
            throw new AuraHandledException('You do not have permission to delete documents.');
        }
        delete as user [SELECT Id FROM ContentDocument WHERE Id = :contentDocumentId WITH USER_MODE LIMIT 1];
    }

    @AuraEnabled(cacheable=true)
    public static List<Case> getSupportCases(Id tripId, String statusFilter) {
        List<String> conditions = new List<String>();
        if (tripId != null) {
            conditions.add('Trip__c = :tripId');
        } else {
            conditions.add('(Trip__c != null OR Is_SOS_Urgent__c = true)');
        }
        if (String.isNotBlank(statusFilter) && statusFilter != 'All') {
            conditions.add('Status = :statusFilter');
        }
        String soql =
            'SELECT Id, CaseNumber, Subject, Description, Status, Priority, Travel_Issue_Category__c, ' +
            'IsEscalated, Escalation_Due_Date__c, Is_SOS_Urgent__c, Trip__c, Trip__r.Name, ' +
            'Booking__c, Booking__r.Name, CreatedDate ' +
            'FROM Case WHERE ' + String.join(conditions, ' AND ') +
            ' ORDER BY Is_SOS_Urgent__c DESC, CreatedDate DESC LIMIT 50';

        List<Case> cases = Database.query(soql, AccessLevel.USER_MODE);
        return (List<Case>) Security.stripInaccessible(AccessType.READABLE, cases).getRecords();
    }

    @AuraEnabled
    public static Case createSupportCase(Case caseRecord) {
        if (caseRecord == null || String.isBlank(caseRecord.Subject)) {
            throw new AuraHandledException('Case Subject is required.');
        }
        if (!Schema.sObjectType.Case.isCreateable()) {
            throw new AuraHandledException('You do not have permission to submit support cases.');
        }
        if (String.isBlank(caseRecord.Status)) {
            caseRecord.Status = 'New';
        }
        if (String.isBlank(caseRecord.Priority)) {
            caseRecord.Priority = 'Medium';
        }
        if (String.isBlank(caseRecord.Origin)) {
            caseRecord.Origin = 'Web';
        }
        try {
            SObjectAccessDecision dec = Security.stripInaccessible(AccessType.CREATABLE, new List<Case>{ caseRecord });
            insert as user dec.getRecords();
            return (Case) dec.getRecords()[0];
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static Case updateCaseStatus(Id caseId, String status, Boolean escalate) {
        if (caseId == null) {
            throw new AuraHandledException('Case ID is required.');
        }
        if (!Schema.sObjectType.Case.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to update support cases.');
        }
        Case upd = new Case(Id = caseId);
        if (String.isNotBlank(status)) {
            upd.Status = status;
        }
        if (escalate == true) {
            upd.IsEscalated = true;
            upd.Priority = 'High';
        }
        SObjectAccessDecision dec = Security.stripInaccessible(AccessType.UPDATABLE, new List<Case>{ upd });
        update as user dec.getRecords();
        return (Case) dec.getRecords()[0];
    }
}
