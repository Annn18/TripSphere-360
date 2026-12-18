/**
 * @description Service and LWC controller for Dynamic Itinerary Builder.
 *              Manages day-wise Itinerary__c records, Activity__c scheduling,
 *              reordering, daily cost rollups, and destination activity suggestions.
 */
public with sharing class ItineraryService {
    public class ActivityInput {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public Id itineraryId { get; set; }
        @AuraEnabled public Id tripId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String category { get; set; }
        @AuraEnabled public Date activityDate { get; set; }
        @AuraEnabled public String startTime { get; set; }
        @AuraEnabled public String endTime { get; set; }
        @AuraEnabled public Integer sequenceOrder { get; set; }
        @AuraEnabled public String locationName { get; set; }
        @AuraEnabled public Decimal latitude { get; set; }
        @AuraEnabled public Decimal longitude { get; set; }
        @AuraEnabled public Decimal estimatedCost { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Boolean isAlternative { get; set; }
        @AuraEnabled public String description { get; set; }
    }

    public class ItineraryDayDTO {
        @AuraEnabled public Itinerary__c itinerary;
        @AuraEnabled public List<ActivityViewDTO> activities;
    }

    public class ActivityViewDTO {
        @AuraEnabled public Id id;
        @AuraEnabled public Id itineraryId;
        @AuraEnabled public Id tripId;
        @AuraEnabled public String name;
        @AuraEnabled public String category;
        @AuraEnabled public Date activityDate;
        @AuraEnabled public String startTimeText;
        @AuraEnabled public String endTimeText;
        @AuraEnabled public Integer sequenceOrder;
        @AuraEnabled public String locationName;
        @AuraEnabled public Decimal latitude;
        @AuraEnabled public Decimal longitude;
        @AuraEnabled public Decimal estimatedCost;
        @AuraEnabled public String status;
        @AuraEnabled public Boolean isAlternative;
        @AuraEnabled public Integer voteCount;
        @AuraEnabled public String description;
    }

    public class ItineraryBoardDTO {
        @AuraEnabled public Trip__c trip;
        @AuraEnabled public List<ItineraryDayDTO> days;
        @AuraEnabled public List<String> suggestedActivities;
        @AuraEnabled public Decimal totalEstimatedCost;
    }

    @AuraEnabled(cacheable=true)
    public static ItineraryBoardDTO getTripItinerary(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        List<Trip__c> trips = [
            SELECT Id, Name, Start_Date__c, End_Date__c, Budget__c,
                   Destination__c, Destination__r.Name, Destination__r.Recommended_Activities__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
        if (trips.isEmpty()) {
            throw new AuraHandledException('Trip not found or inaccessible.');
        }
        Trip__c trip = (Trip__c) Security.stripInaccessible(AccessType.READABLE, trips).getRecords()[0];

        List<Itinerary__c> itineraries = (List<Itinerary__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Trip__c, Day_Number__c, Itinerary_Date__c, Title__c,
                       Daily_Budget__c, Estimated_Day_Cost__c, Summary__c
                FROM Itinerary__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Day_Number__c ASC
            ]
        ).getRecords();

        Map<Id, List<ActivityViewDTO>> activitiesByDay = new Map<Id, List<ActivityViewDTO>>();
        for (Itinerary__c itin : itineraries) {
            activitiesByDay.put(itin.Id, new List<ActivityViewDTO>());
        }

        List<Activity__c> activities = (List<Activity__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Itinerary__c, Trip__c, Category__c, Activity_Date__c,
                       Start_Time__c, End_Time__c, Sequence_Order__c, Location_Name__c,
                       Latitude__c, Longitude__c, Estimated_Cost__c, Status__c,
                       Is_Alternative__c, Vote_Count__c, Description__c
                FROM Activity__c
                WHERE Itinerary__c IN :activitiesByDay.keySet()
                WITH USER_MODE
                ORDER BY Sequence_Order__c ASC NULLS LAST, Start_Time__c ASC NULLS LAST, CreatedDate ASC
            ]
        ).getRecords();

        Decimal totalEstimated = 0;
        for (Activity__c act : activities) {
            ActivityViewDTO view = toViewDTO(act);
            if (activitiesByDay.containsKey(act.Itinerary__c)) {
                activitiesByDay.get(act.Itinerary__c).add(view);
            }
            if (act.Estimated_Cost__c != null && act.Is_Alternative__c != true && act.Status__c != 'Cancelled') {
                totalEstimated += act.Estimated_Cost__c;
            }
        }

        ItineraryBoardDTO board = new ItineraryBoardDTO();
        board.trip = trip;
        board.days = new List<ItineraryDayDTO>();
        for (Itinerary__c itin : itineraries) {
            ItineraryDayDTO dayDto = new ItineraryDayDTO();
            dayDto.itinerary = itin;
            dayDto.activities = activitiesByDay.get(itin.Id);
            board.days.add(dayDto);
        }
        board.suggestedActivities = parseSuggestedActivities(trip.Destination__r != null ? trip.Destination__r.Recommended_Activities__c : null);
        board.totalEstimatedCost = totalEstimated;
        return board;
    }

    @AuraEnabled
    public static List<Itinerary__c> ensureItineraryDays(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }
        if (!Schema.sObjectType.Itinerary__c.isCreateable()) {
            throw new AuraHandledException('You do not have permission to create itinerary days.');
        }

        Trip__c trip = [
            SELECT Id, Start_Date__c, End_Date__c, Budget__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
        if (trip.Start_Date__c == null || trip.End_Date__c == null || trip.End_Date__c < trip.Start_Date__c) {
            throw new AuraHandledException('Trip must have valid Start Date and End Date to generate days.');
        }

        Integer totalDays = Math.min(30, trip.Start_Date__c.daysBetween(trip.End_Date__c) + 1);
        Set<Integer> existingDays = new Set<Integer>();
        for (Itinerary__c itin : [SELECT Day_Number__c FROM Itinerary__c WHERE Trip__c = :tripId WITH USER_MODE]) {
            if (itin.Day_Number__c != null) {
                existingDays.add(Integer.valueOf(itin.Day_Number__c));
            }
        }

        Decimal dailyTarget = (trip.Budget__c != null && totalDays > 0)
            ? (trip.Budget__c / totalDays).setScale(2)
            : 0;

        List<Itinerary__c> toInsert = new List<Itinerary__c>();
        for (Integer dayNum = 1; dayNum <= totalDays; dayNum++) {
            if (!existingDays.contains(dayNum)) {
                Date dayDate = trip.Start_Date__c.addDays(dayNum - 1);
                toInsert.add(new Itinerary__c(
                    Trip__c = tripId,
                    Day_Number__c = dayNum,
                    Itinerary_Date__c = dayDate,
                    Name = 'Day ' + dayNum,
                    Title__c = 'Day ' + dayNum + ' Plan',
                    Daily_Budget__c = dailyTarget
                ));
            }
        }

        if (!toInsert.isEmpty()) {
            SObjectAccessDecision decision = Security.stripInaccessible(AccessType.CREATABLE, toInsert);
            insert as user decision.getRecords();
        }

        return [
            SELECT Id, Name, Day_Number__c, Itinerary_Date__c, Title__c, Daily_Budget__c, Estimated_Day_Cost__c
            FROM Itinerary__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
            ORDER BY Day_Number__c ASC
        ];
    }

    @AuraEnabled
    public static Itinerary__c saveItineraryDay(Itinerary__c itineraryRecord) {
        if (itineraryRecord == null || itineraryRecord.Trip__c == null) {
            throw new AuraHandledException('Trip and Itinerary details are required.');
        }
        try {
            if (itineraryRecord.Id == null) {
                if (!Schema.sObjectType.Itinerary__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to create itinerary days.');
                }
                SObjectAccessDecision dec = Security.stripInaccessible(AccessType.CREATABLE, new List<Itinerary__c>{ itineraryRecord });
                insert as user dec.getRecords();
                return (Itinerary__c) dec.getRecords()[0];
            } else {
                if (!Schema.sObjectType.Itinerary__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update itinerary days.');
                }
                SObjectAccessDecision dec = Security.stripInaccessible(AccessType.UPDATABLE, new List<Itinerary__c>{ itineraryRecord });
                update as user dec.getRecords();
                return (Itinerary__c) dec.getRecords()[0];
            }
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static ActivityViewDTO saveActivity(ActivityInput input) {
        if (input == null || input.itineraryId == null || String.isBlank(input.name)) {
            throw new AuraHandledException('Itinerary day and Activity name are required.');
        }

        Activity__c act = new Activity__c(
            Id = input.id,
            Name = input.name.trim(),
            Category__c = String.isNotBlank(input.category) ? input.category : 'Sightseeing',
            Activity_Date__c = input.activityDate,
            Start_Time__c = parseTime(input.startTime),
            End_Time__c = parseTime(input.endTime),
            Sequence_Order__c = input.sequenceOrder != null ? input.sequenceOrder : 1,
            Location_Name__c = input.locationName,
            Latitude__c = input.latitude,
            Longitude__c = input.longitude,
            Estimated_Cost__c = input.estimatedCost != null ? input.estimatedCost : 0,
            Status__c = String.isNotBlank(input.status) ? input.status : 'Planned',
            Is_Alternative__c = input.isAlternative == true,
            Description__c = input.description
        );

        try {
            if (act.Id == null) {
                if (!Schema.sObjectType.Activity__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to create activities.');
                }
                act.Itinerary__c = input.itineraryId;
                act.Trip__c = input.tripId;
                if (act.Trip__c == null) {
                    Itinerary__c parentDay = [SELECT Trip__c, Itinerary_Date__c FROM Itinerary__c WHERE Id = :input.itineraryId WITH USER_MODE LIMIT 1];
                    act.Trip__c = parentDay.Trip__c;
                    if (act.Activity_Date__c == null) {
                        act.Activity_Date__c = parentDay.Itinerary_Date__c;
                    }
                }
                SObjectAccessDecision dec = Security.stripInaccessible(AccessType.CREATABLE, new List<Activity__c>{ act });
                insert as user dec.getRecords();
                act = (Activity__c) dec.getRecords()[0];
            } else {
                if (!Schema.sObjectType.Activity__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update activities.');
                }
                SObjectAccessDecision dec = Security.stripInaccessible(AccessType.UPDATABLE, new List<Activity__c>{ act });
                update as user dec.getRecords();
                act = (Activity__c) dec.getRecords()[0];
            }
            return toViewDTO(act);
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static void reorderActivities(List<Id> orderedActivityIds) {
        if (orderedActivityIds == null || orderedActivityIds.isEmpty()) {
            return;
        }
        if (!Schema.sObjectType.Activity__c.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to reorder activities.');
        }

        List<Activity__c> updates = new List<Activity__c>();
        Integer orderNum = 1;
        for (Id actId : orderedActivityIds) {
            if (actId != null) {
                updates.add(new Activity__c(Id = actId, Sequence_Order__c = orderNum++));
            }
        }

        if (!updates.isEmpty()) {
            SObjectAccessDecision dec = Security.stripInaccessible(AccessType.UPDATABLE, updates);
            update as user dec.getRecords();
        }
    }

    @AuraEnabled
    public static void deleteActivity(Id activityId) {
        if (activityId == null) {
            throw new AuraHandledException('Activity ID is required.');
        }
        if (!Schema.sObjectType.Activity__c.isDeletable()) {
            throw new AuraHandledException('You do not have permission to delete activities.');
        }
        try {
            delete as user [SELECT Id FROM Activity__c WHERE Id = :activityId WITH USER_MODE LIMIT 1];
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    private static Time parseTime(String timeStr) {
        if (String.isBlank(timeStr)) {
            return null;
        }
        List<String> parts = timeStr.trim().split(':');
        if (parts.size() < 2) {
            return null;
        }
        Integer hh = Integer.valueOf(parts[0]);
        Integer mm = Integer.valueOf(parts[1]);
        return Time.newInstance(hh, mm, 0, 0);
    }

    private static String formatTime(Time t) {
        if (t == null) {
            return '';
        }
        String hh = String.valueOf(t.hour()).leftPad(2, '0');
        String mm = String.valueOf(t.minute()).leftPad(2, '0');
        return hh + ':' + mm;
    }

    private static ActivityViewDTO toViewDTO(Activity__c act) {
        ActivityViewDTO dto = new ActivityViewDTO();
        dto.id = act.Id;
        dto.itineraryId = act.Itinerary__c;
        dto.tripId = act.Trip__c;
        dto.name = act.Name;
        dto.category = act.Category__c;
        dto.activityDate = act.Activity_Date__c;
        dto.startTimeText = formatTime(act.Start_Time__c);
        dto.endTimeText = formatTime(act.End_Time__c);
        dto.sequenceOrder = act.Sequence_Order__c != null ? Integer.valueOf(act.Sequence_Order__c) : 1;
        dto.locationName = act.Location_Name__c;
        dto.latitude = act.Latitude__c;
        dto.longitude = act.Longitude__c;
        dto.estimatedCost = act.Estimated_Cost__c != null ? act.Estimated_Cost__c : 0;
        dto.status = act.Status__c;
        dto.isAlternative = act.Is_Alternative__c == true;
        dto.voteCount = act.Vote_Count__c != null ? Integer.valueOf(act.Vote_Count__c) : 0;
        dto.description = act.Description__c;
        return dto;
    }

    private static List<String> parseSuggestedActivities(String raw) {
        List<String> items = new List<String>();
        if (String.isBlank(raw)) {
            return items;
        }
        for (String s : raw.split('[\\n,;]+')) {
            String trimmed = s.trim();
            if (String.isNotBlank(trimmed)) {
                items.add(trimmed);
            }
        }
        return items;
    }
}
