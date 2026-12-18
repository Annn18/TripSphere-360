/**
 * @description Service and LWC controller for Group Travel Collaboration:
 *              inviting/removing Trip_Member__c collaborators, managing roles,
 *              voting on candidate destinations & activities, and sharing access.
 */
public with sharing class GroupTripService {
    public class DestinationVoteDTO {
        @AuraEnabled public Id destinationId;
        @AuraEnabled public String destinationName;
        @AuraEnabled public Integer voteCount;
    }

    public class GroupWorkspaceDTO {
        @AuraEnabled public List<Trip_Member__c> members;
        @AuraEnabled public List<User> availableUsers;
        @AuraEnabled public List<Destination__c> candidateDestinations;
        @AuraEnabled public List<DestinationVoteDTO> destinationVotes;
        @AuraEnabled public List<Activity__c> activities;
        @AuraEnabled public Id currentUserId;
    }

    @AuraEnabled(cacheable=true)
    public static GroupWorkspaceDTO getGroupWorkspace(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        GroupWorkspaceDTO dto = new GroupWorkspaceDTO();
        dto.currentUserId = UserInfo.getUserId();

        dto.members = (List<Trip_Member__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Trip__c, User__c, User__r.Name, Contact__c, Contact__r.Name,
                       Member_Name__c, Member_Email__c, Role__c, Invitation_Status__c,
                       Total_Paid__c, Net_Balance__c, Preferred_Destination__c, Preferred_Destination__r.Name
                FROM Trip_Member__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY CreatedDate ASC
            ]
        ).getRecords();

        dto.availableUsers = [
            SELECT Id, Name, Email
            FROM User
            WHERE IsActive = true AND UserType = 'Standard'
            ORDER BY Name ASC
            LIMIT 50
        ];

        dto.candidateDestinations = (List<Destination__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, City__c, Country__c
                FROM Destination__c
                WHERE Is_Active__c = true
                WITH USER_MODE
                ORDER BY Popularity_Score__c DESC NULLS LAST, Name ASC
                LIMIT 25
            ]
        ).getRecords();

        // Aggregate destination votes from Trip_Member__c
        Map<Id, Integer> counts = new Map<Id, Integer>();
        Map<Id, String> names = new Map<Id, String>();
        for (Trip_Member__c m : dto.members) {
            if (m.Preferred_Destination__c != null) {
                Integer c = counts.containsKey(m.Preferred_Destination__c) ? counts.get(m.Preferred_Destination__c) : 0;
                counts.put(m.Preferred_Destination__c, c + 1);
                names.put(m.Preferred_Destination__c, m.Preferred_Destination__r != null ? m.Preferred_Destination__r.Name : 'Destination');
            }
        }
        dto.destinationVotes = new List<DestinationVoteDTO>();
        for (Id destId : counts.keySet()) {
            DestinationVoteDTO v = new DestinationVoteDTO();
            v.destinationId = destId;
            v.destinationName = names.get(destId);
            v.voteCount = counts.get(destId);
            dto.destinationVotes.add(v);
        }

        dto.activities = (List<Activity__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Category__c, Activity_Date__c, Location_Name__c,
                       Estimated_Cost__c, Vote_Count__c, Voted_By_User_Ids__c, Is_Alternative__c
                FROM Activity__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Vote_Count__c DESC NULLS LAST, Activity_Date__c ASC NULLS LAST
                LIMIT 50
            ]
        ).getRecords();

        return dto;
    }

    @AuraEnabled
    public static Trip_Member__c addOrUpdateMember(Trip_Member__c memberRecord) {
        if (memberRecord == null || memberRecord.Trip__c == null) {
            throw new AuraHandledException('Trip and Member details are required.');
        }

        try {
            if (memberRecord.User__c != null && String.isBlank(memberRecord.Member_Name__c)) {
                List<User> users = [SELECT Name, Email FROM User WHERE Id = :memberRecord.User__c LIMIT 1];
                if (!users.isEmpty()) {
                    memberRecord.Member_Name__c = users[0].Name;
                    if (String.isBlank(memberRecord.Member_Email__c)) {
                        memberRecord.Member_Email__c = users[0].Email;
                    }
                }
            }
            if (String.isBlank(memberRecord.Role__c)) {
                memberRecord.Role__c = 'Participant';
            }
            if (String.isBlank(memberRecord.Invitation_Status__c)) {
                memberRecord.Invitation_Status__c = 'Invited';
            }

            if (memberRecord.Id == null) {
                if (!Schema.sObjectType.Trip_Member__c.isCreateable()) {
                    throw new AuraHandledException('You do not have permission to add trip members.');
                }
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.CREATABLE,
                    new List<Trip_Member__c>{ memberRecord }
                );
                insert as user dec.getRecords();

                // Flag Trip as group trip
                if (Schema.sObjectType.Trip__c.isUpdateable()) {
                    update as user new Trip__c(Id = memberRecord.Trip__c, Is_Group_Trip__c = true);
                }
                return (Trip_Member__c) dec.getRecords()[0];
            } else {
                if (!Schema.sObjectType.Trip_Member__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to update trip members.');
                }
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.UPDATABLE,
                    new List<Trip_Member__c>{ memberRecord }
                );
                update as user dec.getRecords();
                return (Trip_Member__c) dec.getRecords()[0];
            }
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static void removeMember(Id memberId) {
        if (memberId == null) {
            throw new AuraHandledException('Member ID is required.');
        }
        if (!Schema.sObjectType.Trip_Member__c.isDeletable() && !Schema.sObjectType.Trip_Member__c.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to remove trip members.');
        }
        try {
            Integer shareRefs = [SELECT COUNT() FROM Expense_Share__c WHERE Trip_Member__c = :memberId WITH USER_MODE];
            if (shareRefs > 0) {
                if (!Schema.sObjectType.Trip_Member__c.isUpdateable()) {
                    throw new AuraHandledException('You do not have permission to remove trip members.');
                }
                update as user new Trip_Member__c(Id = memberId, Invitation_Status__c = 'Removed');
            } else {
                if (!Schema.sObjectType.Trip_Member__c.isDeletable()) {
                    throw new AuraHandledException('You do not have permission to remove trip members.');
                }
                delete as user [SELECT Id FROM Trip_Member__c WHERE Id = :memberId WITH USER_MODE LIMIT 1];
            }
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static void voteForDestination(Id tripId, Id destinationId) {
        if (tripId == null || destinationId == null) {
            throw new AuraHandledException('Trip and Destination are required to vote.');
        }
        if (!Schema.sObjectType.Trip_Member__c.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to cast destination votes.');
        }

        Id uid = UserInfo.getUserId();
        List<Trip_Member__c> memberships = [
            SELECT Id
            FROM Trip_Member__c
            WHERE Trip__c = :tripId AND User__c = :uid
            WITH USER_MODE
            LIMIT 1
        ];
        if (memberships.isEmpty()) {
            if (!Schema.sObjectType.Trip_Member__c.isCreateable()) {
                throw new AuraHandledException('Only trip members can vote on destinations.');
            }
            User u = [SELECT Name, Email FROM User WHERE Id = :uid LIMIT 1];
            Trip_Member__c m = new Trip_Member__c(
                Trip__c = tripId,
                User__c = uid,
                Member_Name__c = u.Name,
                Member_Email__c = u.Email,
                Role__c = 'Participant',
                Invitation_Status__c = 'Accepted',
                Preferred_Destination__c = destinationId
            );
            insert as user m;
        } else {
            Trip_Member__c upd = new Trip_Member__c(
                Id = memberships[0].Id,
                Preferred_Destination__c = destinationId
            );
            update as user upd;
        }
    }

    @AuraEnabled
    public static Integer toggleActivityVote(Id activityId) {
        if (activityId == null) {
            throw new AuraHandledException('Activity ID is required.');
        }
        if (!Schema.sObjectType.Activity__c.isUpdateable()) {
            throw new AuraHandledException('You do not have permission to vote on activities.');
        }

        Activity__c act = [
            SELECT Id, Vote_Count__c, Voted_By_User_Ids__c
            FROM Activity__c
            WHERE Id = :activityId
            WITH USER_MODE
            LIMIT 1
        ];

        String uidStr = String.valueOf(UserInfo.getUserId());
        Set<String> voters = new Set<String>();
        if (String.isNotBlank(act.Voted_By_User_Ids__c)) {
            for (String s : act.Voted_By_User_Ids__c.split(',')) {
                if (String.isNotBlank(s.trim())) {
                    voters.add(s.trim());
                }
            }
        }

        if (voters.contains(uidStr)) {
            voters.remove(uidStr);
        } else {
            voters.add(uidStr);
        }

        Integer newCount = voters.size();
        act.Vote_Count__c = newCount;
        act.Voted_By_User_Ids__c = String.join(new List<String>(voters), ',');
        update as user act;
        return newCount;
    }
}
