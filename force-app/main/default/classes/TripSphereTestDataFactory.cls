/**
 * @description Shared test data factory for TripSphere 360 Apex tests.
 */
@IsTest
public class TripSphereTestDataFactory {
    public static User createTestUser(String aliasPrefix, String permSetApiName) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String unique = aliasPrefix + String.valueOf(Math.abs(Crypto.getRandomInteger())).substring(0, 5);
        User u = new User(
            FirstName = 'Test',
            LastName = aliasPrefix,
            Alias = unique.substring(0, Math.min(8, unique.length())),
            Email = unique + '@tripsphere360.test',
            Username = unique + '@tripsphere360.test.' + UserInfo.getOrganizationId(),
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Asia/Kolkata',
            ProfileId = p.Id
        );
        insert u;

        if (String.isNotBlank(permSetApiName)) {
            PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = :permSetApiName LIMIT 1];
            insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        }
        return u;
    }

    public static Destination__c createDestination(String name, String city, String category, Decimal dailyCost) {
        Destination__c d = new Destination__c(
            Name = name,
            City__c = city,
            Country__c = 'India',
            Region__c = 'Asia',
            Category__c = category,
            Best_Season__c = 'Winter',
            Ideal_Weather__c = 'Cool & Crisp',
            Estimated_Daily_Cost__c = dailyCost,
            Estimated_Cost__c = dailyCost * 4,
            Popularity_Score__c = 90,
            Is_Popular__c = true,
            Is_Active__c = true,
            Latitude__c = 32.2396,
            Longitude__c = 77.1887,
            Travel_Interests__c = 'Trekking;Photography',
            Emergency_Helpline__c = '112',
            Emergency_Notes__c = 'Local Tourist Assistance',
            Recommended_Activities__c = 'Valley Trek, Old Town Walk, Sunset Point',
            Description__c = 'Test destination description.'
        );
        insert d;
        return d;
    }

    public static Travel_Package__c createPackage(Id destinationId, Integer days, Decimal price) {
        Travel_Package__c pkg = new Travel_Package__c(
            Name = 'Explorer Package',
            Destination__c = destinationId,
            Category__c = 'Mountains',
            Duration_Days__c = days,
            Base_Price__c = price,
            Max_Travellers__c = 8,
            Is_Active__c = true,
            Inclusions__c = 'Stay and Breakfast'
        );
        insert pkg;
        return pkg;
    }

    public static Trip__c createTrip(Id destinationId, Decimal budget, Date startDate, Date endDate) {
        Trip__c t = new Trip__c(
            Name = 'Test Himalayan Trip',
            Destination__c = destinationId,
            Status__c = 'Planning',
            Start_Date__c = startDate,
            End_Date__c = endDate,
            Budget__c = budget,
            Number_of_Travellers__c = 2,
            Starting_Location__c = 'Delhi',
            Weather_Preference__c = 'Cool & Crisp',
            Is_Group_Trip__c = true
        );
        insert t;
        return t;
    }
}
