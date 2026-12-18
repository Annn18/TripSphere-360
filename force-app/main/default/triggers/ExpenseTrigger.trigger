trigger ExpenseTrigger on Expense__c (after insert, after update, after delete, after undelete) {
    new ExpenseTriggerHandler().run();
}
