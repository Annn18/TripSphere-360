/**
 * @description Controller providing real-time Salesforce KPIs, upcoming trips, bookings,
 *              recent activities, alerts, and analytics aggregations for TripSphere 360.
 */
public with sharing class TripDashboardController {
    public class DashboardSummaryDTO {
        @AuraEnabled public String currentUserName;
        @AuraEnabled public Integer totalTrips;
        @AuraEnabled public Decimal totalPlannedBudget;
        @AuraEnabled public Decimal totalExpenses;
        @AuraEnabled public Decimal budgetUtilizationPct;
        @AuraEnabled public List<Trip__c> upcomingTrips;
        @AuraEnabled public List<Destination__c> popularDestinations;
        @AuraEnabled public List<Booking__c> upcomingBookings;
        @AuraEnabled public List<Activity__c> recentActivities;
        @AuraEnabled public List<Travel_Alert__c> travelAlerts;
    }

    public class CategoryMetricDTO {
        @AuraEnabled public String label;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Integer count;
        @AuraEnabled public Decimal sharePct;
    }

    public class AnalyticsDTO {
        @AuraEnabled public Integer totalTrips;
        @AuraEnabled public Integer totalBookings;
        @AuraEnabled public Integer confirmedBookings;
        @AuraEnabled public Integer cancelledBookings;
        @AuraEnabled public Decimal cancellationRatePct;
        @AuraEnabled public Decimal totalConfirmedRevenue;
        @AuraEnabled public Decimal averageTripBudget;
        @AuraEnabled public Decimal totalExpenses;
        @AuraEnabled public List<CategoryMetricDTO> expensesByCategory;
        @AuraEnabled public List<CategoryMetricDTO> tripsByStatus;
        @AuraEnabled public List<CategoryMetricDTO> topDestinations;
    }

    @AuraEnabled(cacheable=true)
    public static DashboardSummaryDTO getHomeDashboard() {
        DashboardSummaryDTO dto = new DashboardSummaryDTO();
        dto.currentUserName = UserInfo.getName();

        AggregateResult[] tripAgg = [
            SELECT COUNT(Id) cnt, SUM(Budget__c) totBudget, SUM(Actual_Expense__c) totExp
            FROM Trip__c
            WITH USER_MODE
        ];
        dto.totalTrips = Integer.valueOf(tripAgg[0].get('cnt'));
        dto.totalPlannedBudget = (Decimal) tripAgg[0].get('totBudget');
        if (dto.totalPlannedBudget == null) dto.totalPlannedBudget = 0;
        dto.totalExpenses = (Decimal) tripAgg[0].get('totExp');
        if (dto.totalExpenses == null) dto.totalExpenses = 0;
        dto.budgetUtilizationPct = dto.totalPlannedBudget > 0
            ? ((dto.totalExpenses / dto.totalPlannedBudget) * 100).setScale(1)
            : 0;

        Date todayDate = Date.today();
        dto.upcomingTrips = (List<Trip__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Destination__c, Destination__r.Name, Status__c,
                       Start_Date__c, End_Date__c, Duration_Days__c, Budget__c, Actual_Expense__c
                FROM Trip__c
                WHERE End_Date__c >= :todayDate AND Status__c != 'Cancelled'
                WITH USER_MODE
                ORDER BY Start_Date__c ASC
                LIMIT 6
            ]
        ).getRecords();

        dto.popularDestinations = (List<Destination__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, City__c, Country__c, Region__c, Category__c, Best_Season__c,
                       Ideal_Weather__c, Estimated_Daily_Cost__c, Estimated_Cost__c,
                       Is_Popular__c, Image_URL__c, Recommended_Activities__c, Description__c
                FROM Destination__c
                WHERE Is_Active__c = true
                WITH USER_MODE
                ORDER BY Is_Popular__c DESC, Popularity_Score__c DESC NULLS LAST
                LIMIT 4
            ]
        ).getRecords();

        dto.upcomingBookings = (List<Booking__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Trip__c, Trip__r.Name, Booking_Type__c, Provider_Name__c,
                       Booking_Reference__c, Status__c, Is_Simulated__c, Check_In_Date__c, Amount__c
                FROM Booking__c
                WHERE Status__c IN ('Pending', 'Confirmed')
                WITH USER_MODE
                ORDER BY Check_In_Date__c ASC NULLS LAST, CreatedDate DESC
                LIMIT 6
            ]
        ).getRecords();

        dto.recentActivities = (List<Activity__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Trip__c, Trip__r.Name, Category__c, Activity_Date__c,
                       Location_Name__c, Estimated_Cost__c, Status__c
                FROM Activity__c
                WITH USER_MODE
                ORDER BY Activity_Date__c ASC NULLS LAST, CreatedDate DESC
                LIMIT 6
            ]
        ).getRecords();

        dto.travelAlerts = (List<Travel_Alert__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Trip__c, Trip__r.Name, Alert_Type__c, Severity__c,
                       Title__c, Message__c, Is_Read__c, Is_Demo_Data__c, Alert_Date__c
                FROM Travel_Alert__c
                WITH USER_MODE
                ORDER BY Is_Read__c ASC, Alert_Date__c DESC NULLS LAST, CreatedDate DESC
                LIMIT 8
            ]
        ).getRecords();

        return dto;
    }

    @AuraEnabled(cacheable=true)
    public static AnalyticsDTO getTravelAnalytics() {
        AnalyticsDTO dto = new AnalyticsDTO();

        AggregateResult[] tripAgg = [
            SELECT COUNT(Id) cnt, AVG(Budget__c) avgB, SUM(Actual_Expense__c) sumExp
            FROM Trip__c
            WITH USER_MODE
        ];
        dto.totalTrips = Integer.valueOf(tripAgg[0].get('cnt'));
        dto.averageTripBudget = tripAgg[0].get('avgB') != null
            ? ((Decimal) tripAgg[0].get('avgB')).setScale(0)
            : 0;
        dto.totalExpenses = tripAgg[0].get('sumExp') != null
            ? ((Decimal) tripAgg[0].get('sumExp')).setScale(2)
            : 0;

        Integer totalBk = 0;
        Integer confirmedBk = 0;
        Integer cancelledBk = 0;
        Decimal confirmedRev = 0;

        for (AggregateResult ar : [
            SELECT Status__c statusVal, COUNT(Id) cnt, SUM(Amount__c) amt
            FROM Booking__c
            WITH USER_MODE
            GROUP BY Status__c
        ]) {
            String st = (String) ar.get('statusVal');
            Integer cnt = Integer.valueOf(ar.get('cnt'));
            Decimal amt = (Decimal) ar.get('amt');
            if (amt == null) amt = 0;
            totalBk += cnt;
            if (st == 'Confirmed' || st == 'Completed') {
                confirmedBk += cnt;
                confirmedRev += amt;
            } else if (st == 'Cancelled') {
                cancelledBk += cnt;
            }
        }

        dto.totalBookings = totalBk;
        dto.confirmedBookings = confirmedBk;
        dto.cancelledBookings = cancelledBk;
        dto.totalConfirmedRevenue = confirmedRev.setScale(2);
        dto.cancellationRatePct = totalBk > 0
            ? ((Decimal.valueOf(cancelledBk) / Decimal.valueOf(totalBk)) * 100).setScale(1)
            : 0;

        // Expenses by category
        dto.expensesByCategory = new List<CategoryMetricDTO>();
        for (AggregateResult ar : [
            SELECT Category__c cat, COUNT(Id) cnt, SUM(Amount__c) amt
            FROM Expense__c
            WITH USER_MODE
            GROUP BY Category__c
            ORDER BY SUM(Amount__c) DESC
        ]) {
            Decimal amt = (Decimal) ar.get('amt');
            if (amt == null) amt = 0;
            CategoryMetricDTO m = new CategoryMetricDTO();
            m.label = (String) ar.get('cat');
            m.count = Integer.valueOf(ar.get('cnt'));
            m.amount = amt.setScale(0);
            m.sharePct = dto.totalExpenses > 0 ? ((amt / dto.totalExpenses) * 100).setScale(1) : 0;
            dto.expensesByCategory.add(m);
        }

        // Trips by status
        dto.tripsByStatus = new List<CategoryMetricDTO>();
        for (AggregateResult ar : [
            SELECT Status__c st, COUNT(Id) cnt, SUM(Budget__c) bud
            FROM Trip__c
            WITH USER_MODE
            GROUP BY Status__c
        ]) {
            Integer cnt = Integer.valueOf(ar.get('cnt'));
            CategoryMetricDTO m = new CategoryMetricDTO();
            m.label = (String) ar.get('st');
            m.count = cnt;
            m.amount = ar.get('bud') != null ? ((Decimal) ar.get('bud')).setScale(0) : 0;
            m.sharePct = dto.totalTrips > 0 ? ((Decimal.valueOf(cnt) / Decimal.valueOf(dto.totalTrips)) * 100).setScale(1) : 0;
            dto.tripsByStatus.add(m);
        }

        // Top destinations by trip count
        dto.topDestinations = new List<CategoryMetricDTO>();
        for (AggregateResult ar : [
            SELECT Destination__r.Name destName, COUNT(Id) cnt, SUM(Budget__c) bud
            FROM Trip__c
            WHERE Destination__c != null
            WITH USER_MODE
            GROUP BY Destination__r.Name
            ORDER BY COUNT(Id) DESC
            LIMIT 6
        ]) {
            Integer cnt = Integer.valueOf(ar.get('cnt'));
            CategoryMetricDTO m = new CategoryMetricDTO();
            m.label = (String) ar.get('destName');
            m.count = cnt;
            m.amount = ar.get('bud') != null ? ((Decimal) ar.get('bud')).setScale(0) : 0;
            m.sharePct = dto.totalTrips > 0 ? ((Decimal.valueOf(cnt) / Decimal.valueOf(dto.totalTrips)) * 100).setScale(1) : 0;
            dto.topDestinations.add(m);
        }

        return dto;
    }
}
