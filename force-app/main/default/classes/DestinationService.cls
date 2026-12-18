/**
 * @description Service and Aura/LWC controller for browsing, searching, filtering,
 *              and managing Travel Destinations and Travel Packages.
 *              Enforces sharing, CRUD, and FLS via USER_MODE and Security.stripInaccessible.
 */
public with sharing class DestinationService {
    public class DestinationFilterOptions {
        @AuraEnabled public List<String> regions;
        @AuraEnabled public List<String> categories;
        @AuraEnabled public List<String> seasons;
        @AuraEnabled public List<String> weatherOptions;
        @AuraEnabled public List<String> interests;
    }

    public class DestinationDetailDTO {
        @AuraEnabled public Destination__c destination;
        @AuraEnabled public List<Travel_Package__c> packages;
        @AuraEnabled public List<Travel_Alert__c> alerts;
    }

    @AuraEnabled(cacheable=true)
    public static DestinationFilterOptions getFilterOptions() {
        DestinationFilterOptions opts = new DestinationFilterOptions();
        opts.regions = getPicklistValues(Destination__c.Region__c);
        opts.categories = getPicklistValues(Destination__c.Category__c);
        opts.seasons = getPicklistValues(Destination__c.Best_Season__c);
        opts.weatherOptions = getPicklistValues(Destination__c.Ideal_Weather__c);
        opts.interests = getPicklistValues(Destination__c.Travel_Interests__c);
        return opts;
    }

    @AuraEnabled(cacheable=true)
    public static List<Destination__c> searchDestinations(
        String searchTerm,
        String region,
        String category,
        String season,
        Decimal maxBudget,
        Boolean popularOnly
    ) {
        String cleanSearch = String.isNotBlank(searchTerm) ? searchTerm.trim() : null;
        Set<Id> soslIds = null;

        if (String.isNotBlank(cleanSearch) && cleanSearch.length() >= 2) {
            String escapedSearch = String.escapeSingleQuotes(cleanSearch);
            List<List<SObject>> soslResults = [
                FIND :escapedSearch
                IN ALL FIELDS
                RETURNING Destination__c(Id WHERE Is_Active__c = true)
                LIMIT 100
            ];
            soslIds = new Set<Id>();
            for (SObject record : soslResults[0]) {
                soslIds.add(record.Id);
            }
        }

        List<String> conditions = new List<String>{ 'Is_Active__c = true' };
        String likePattern = String.isNotBlank(cleanSearch) ? '%' + cleanSearch + '%' : null;

        if (soslIds != null && !soslIds.isEmpty()) {
            conditions.add('(Id IN :soslIds OR Name LIKE :likePattern OR City__c LIKE :likePattern OR Country__c LIKE :likePattern)');
        } else if (String.isNotBlank(likePattern)) {
            conditions.add('(Name LIKE :likePattern OR City__c LIKE :likePattern OR Country__c LIKE :likePattern)');
        }

        if (String.isNotBlank(region) && region != 'All') {
            conditions.add('Region__c = :region');
        }
        if (String.isNotBlank(category) && category != 'All') {
            conditions.add('Category__c = :category');
        }
        if (String.isNotBlank(season) && season != 'All') {
            conditions.add('Best_Season__c = :season');
        }
        if (maxBudget != null && maxBudget > 0) {
            conditions.add('(Estimated_Cost__c <= :maxBudget OR Estimated_Daily_Cost__c <= :maxBudget)');
        }
        if (popularOnly == true) {
            conditions.add('Is_Popular__c = true');
        }

        String soql =
            'SELECT Id, Name, City__c, Country__c, Region__c, Category__c, Best_Season__c, ' +
            'Ideal_Weather__c, Estimated_Daily_Cost__c, Estimated_Cost__c, Popularity_Score__c, ' +
            'Is_Popular__c, Is_Active__c, Image_URL__c, Latitude__c, Longitude__c, ' +
            'Travel_Interests__c, Emergency_Helpline__c, Emergency_Notes__c, ' +
            'Recommended_Activities__c, Description__c, ' +
            '(SELECT Id, Name, Category__c, Duration_Days__c, Base_Price__c, Max_Travellers__c, Inclusions__c, Description__c ' +
            'FROM Travel_Packages__r WHERE Is_Active__c = true ORDER BY Base_Price__c ASC) ' +
            'FROM Destination__c WHERE ' + String.join(conditions, ' AND ') +
            ' ORDER BY Is_Popular__c DESC, Popularity_Score__c DESC NULLS LAST, Name ASC LIMIT 100';

        List<Destination__c> results = Database.query(soql, AccessLevel.USER_MODE);
        return (List<Destination__c>) Security.stripInaccessible(AccessType.READABLE, results).getRecords();
    }

    @AuraEnabled(cacheable=true)
    public static DestinationDetailDTO getDestinationDetails(Id destinationId) {
        if (destinationId == null) {
            throw new AuraHandledException('Destination ID is required.');
        }
        List<Destination__c> destinations = [
            SELECT Id, Name, City__c, Country__c, Region__c, Category__c, Best_Season__c,
                   Ideal_Weather__c, Estimated_Daily_Cost__c, Estimated_Cost__c, Popularity_Score__c,
                   Is_Popular__c, Is_Active__c, Image_URL__c, Latitude__c, Longitude__c,
                   Travel_Interests__c, Emergency_Helpline__c, Emergency_Notes__c,
                   Recommended_Activities__c, Description__c
            FROM Destination__c
            WHERE Id = :destinationId
            WITH USER_MODE
            LIMIT 1
        ];
        if (destinations.isEmpty()) {
            throw new AuraHandledException('Destination not found or inaccessible.');
        }

        DestinationDetailDTO dto = new DestinationDetailDTO();
        dto.destination = (Destination__c) Security.stripInaccessible(AccessType.READABLE, destinations).getRecords()[0];

        List<Travel_Package__c> packages = [
            SELECT Id, Name, Destination__c, Category__c, Duration_Days__c, Base_Price__c,
                   Max_Travellers__c, Inclusions__c, Description__c, Is_Active__c
            FROM Travel_Package__c
            WHERE Destination__c = :destinationId AND Is_Active__c = true
            WITH USER_MODE
            ORDER BY Base_Price__c ASC
        ];
        dto.packages = (List<Travel_Package__c>) Security.stripInaccessible(AccessType.READABLE, packages).getRecords();

        List<Travel_Alert__c> alerts = [
            SELECT Id, Name, Alert_Type__c, Severity__c, Title__c, Message__c, Alert_Date__c, Is_Demo_Data__c
            FROM Travel_Alert__c
            WHERE Destination__c = :destinationId
            WITH USER_MODE
            ORDER BY Alert_Date__c DESC NULLS LAST, CreatedDate DESC
            LIMIT 5
        ];
        dto.alerts = (List<Travel_Alert__c>) Security.stripInaccessible(AccessType.READABLE, alerts).getRecords();
        return dto;
    }

    @AuraEnabled
    public static Destination__c saveDestination(Destination__c destinationRecord) {
        if (destinationRecord == null) {
            throw new AuraHandledException('Destination details are required.');
        }
        try {
            if (destinationRecord.Id == null) {
                if (!Schema.sObjectType.Destination__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to create destinations.');
                }
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.CREATABLE,
                    new List<Destination__c>{ destinationRecord }
                );
                insert as user decision.getRecords();
                return (Destination__c) decision.getRecords()[0];
            } else {
                if (!Schema.sObjectType.Destination__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update destinations.');
                }
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.UPDATABLE,
                    new List<Destination__c>{ destinationRecord }
                );
                update as user decision.getRecords();
                return (Destination__c) decision.getRecords()[0];
            }
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static Travel_Package__c saveTravelPackage(Travel_Package__c packageRecord) {
        if (packageRecord == null || packageRecord.Destination__c == null) {
            throw new AuraHandledException('Travel Package and Destination are required.');
        }
        try {
            if (packageRecord.Id == null) {
                if (!Schema.sObjectType.Travel_Package__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to create travel packages.');
                }
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.CREATABLE,
                    new List<Travel_Package__c>{ packageRecord }
                );
                insert as user decision.getRecords();
                return (Travel_Package__c) decision.getRecords()[0];
            } else {
                if (!Schema.sObjectType.Travel_Package__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update travel packages.');
                }
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.UPDATABLE,
                    new List<Travel_Package__c>{ packageRecord }
                );
                update as user decision.getRecords();
                return (Travel_Package__c) decision.getRecords()[0];
            }
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    private static List<String> getPicklistValues(Schema.SObjectField fieldRef) {
        List<String> values = new List<String>();
        for (Schema.PicklistEntry entry : fieldRef.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }
}
