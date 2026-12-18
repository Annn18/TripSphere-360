trigger TripTrigger on Trip__c (before update, after update) {
    new TripTriggerHandler().run();
}
