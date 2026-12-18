/**
 * @description Trigger handler for Trip_Member__c.
 *              Synchronizes Apex Managed Sharing (Trip__Share) for collaborating Users.
 */
public without sharing class TripMemberTriggerHandler extends TriggerHandler {
    protected override void afterInsert() {
        syncSharing((List<Trip_Member__c>) Trigger.new);
    }

    protected override void afterUpdate() {
        syncSharing((List<Trip_Member__c>) Trigger.new);
    }

    protected override void afterDelete() {
        syncSharing((List<Trip_Member__c>) Trigger.old);
    }

    private void syncSharing(List<Trip_Member__c> members) {
        Set<Id> tripIds = new Set<Id>();
        for (Trip_Member__c m : members) {
            if (m.Trip__c != null) {
                tripIds.add(m.Trip__c);
            }
        }
        if (tripIds.isEmpty()) {
            return;
        }
        syncTripShares(tripIds);
    }

    public static void syncTripShares(Set<Id> tripIds) {
        if (tripIds == null || tripIds.isEmpty()) {
            return;
        }

        Map<Id, Id> ownerByTrip = new Map<Id, Id>();
        for (Trip__c t : [SELECT Id, OwnerId FROM Trip__c WHERE Id IN :tripIds]) {
            ownerByTrip.put(t.Id, t.OwnerId);
        }

        // Desired shares: TripId -> (UserId -> AccessLevel)
        Map<Id, Map<Id, String>> desiredAccess = new Map<Id, Map<Id, String>>();
        for (Id tid : tripIds) {
            desiredAccess.put(tid, new Map<Id, String>());
        }

        for (Trip_Member__c m : [
            SELECT Id, Trip__c, User__c, Role__c, Invitation_Status__c
            FROM Trip_Member__c
            WHERE Trip__c IN :tripIds
              AND User__c != null
              AND Invitation_Status__c IN ('Invited', 'Accepted')
        ]) {
            if (m.User__c == ownerByTrip.get(m.Trip__c)) {
                continue; // Owner already has Full access
            }
            String level = (m.Role__c == 'Viewer') ? 'Read' : 'Edit';
            Map<Id, String> userMap = desiredAccess.get(m.Trip__c);
            if (!userMap.containsKey(m.User__c) || level == 'Edit') {
                userMap.put(m.User__c, level);
            }
        }

        List<Trip__Share> existingShares = [
            SELECT Id, ParentId, UserOrGroupId, AccessLevel
            FROM Trip__Share
            WHERE ParentId IN :tripIds
              AND RowCause = :Schema.Trip__Share.RowCause.Trip_Collaborator__c
        ];

        Map<String, Trip__Share> existingByKey = new Map<String, Trip__Share>();
        List<Trip__Share> toDelete = new List<Trip__Share>();
        for (Trip__Share s : existingShares) {
            String key = s.ParentId + ':' + s.UserOrGroupId;
            Map<Id, String> desired = desiredAccess.get(s.ParentId);
            if (desired == null || !desired.containsKey(s.UserOrGroupId)) {
                toDelete.add(s);
            } else {
                existingByKey.put(key, s);
            }
        }

        List<Trip__Share> toUpsert = new List<Trip__Share>();
        for (Id tid : desiredAccess.keySet()) {
            Map<Id, String> userMap = desiredAccess.get(tid);
            for (Id uid : userMap.keySet()) {
                String desiredLevel = userMap.get(uid);
                String key = tid + ':' + uid;
                Trip__Share existing = existingByKey.get(key);
                if (existing == null) {
                    toUpsert.add(new Trip__Share(
                        ParentId = tid,
                        UserOrGroupId = uid,
                        AccessLevel = desiredLevel,
                        RowCause = Schema.Trip__Share.RowCause.Trip_Collaborator__c
                    ));
                } else if (existing.AccessLevel != desiredLevel) {
                    existing.AccessLevel = desiredLevel;
                    toUpsert.add(existing);
                }
            }
        }

        if (!toDelete.isEmpty()) {
            delete toDelete;
        }
        if (!toUpsert.isEmpty()) {
            upsert toUpsert;
        }
    }
}
