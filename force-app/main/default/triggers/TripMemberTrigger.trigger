trigger TripMemberTrigger on Trip_Member__c (after insert, after update, after delete) {
    new TripMemberTriggerHandler().run();
}
