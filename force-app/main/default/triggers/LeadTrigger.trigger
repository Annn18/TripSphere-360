trigger LeadTrigger on Lead(before insert, before update) {
    if (Trigger.isBefore && Trigger.isInsert) {
        LeadTriggerHandler.handleBeforeInsert(Trigger.new);
    } else if (Trigger.isBefore && Trigger.isUpdate) {
        LeadTriggerHandler.handleBeforeUpdate(Trigger.new, Trigger.oldMap);
    }
}
