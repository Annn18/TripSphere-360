/**
 * @description Lightweight, recursion-safe Trigger Handler base class.
 *              Follows Salesforce Trigger Handler pattern with bypass controls for tests/bulk ops.
 */
public virtual class TriggerHandler {
    private static Set<String> bypassedHandlers = new Set<String>();

    public static void bypass(String handlerName) {
        if (String.isNotBlank(handlerName)) {
            bypassedHandlers.add(handlerName);
        }
    }

    public static void clearBypass(String handlerName) {
        bypassedHandlers.remove(handlerName);
    }

    public static Boolean isBypassed(String handlerName) {
        return bypassedHandlers.contains(handlerName);
    }

    public void run() {
        String name = getHandlerName();
        if (isBypassed(name) || !Trigger.isExecuting) {
            return;
        }

        if (Trigger.isBefore) {
            if (Trigger.isInsert) {
                beforeInsert();
            } else if (Trigger.isUpdate) {
                beforeUpdate();
            } else if (Trigger.isDelete) {
                beforeDelete();
            }
        } else if (Trigger.isAfter) {
            if (Trigger.isInsert) {
                afterInsert();
            } else if (Trigger.isUpdate) {
                afterUpdate();
            } else if (Trigger.isDelete) {
                afterDelete();
            } else if (Trigger.isUndelete) {
                afterUndelete();
            }
        }
    }

    protected virtual String getHandlerName() {
        return String.valueOf(this).substringBefore(':');
    }

    protected virtual void beforeInsert() {}
    protected virtual void beforeUpdate() {}
    protected virtual void beforeDelete() {}
    protected virtual void afterInsert() {}
    protected virtual void afterUpdate() {}
    protected virtual void afterDelete() {}
    protected virtual void afterUndelete() {}
}
