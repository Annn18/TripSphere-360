trigger SalesFollowUpTrigger on Sales_Follow_Up__c(
    after insert,
    after update,
    after delete,
    after undelete
) {
    if (Trigger.isAfter) {
        if (Trigger.isDelete) {
            SalesFollowUpTriggerHandler.handleAfterChange(null, Trigger.old);
        } else {
            SalesFollowUpTriggerHandler.handleAfterChange(Trigger.new, Trigger.old);
        }
    }
}
