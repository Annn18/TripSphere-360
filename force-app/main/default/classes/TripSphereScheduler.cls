/**
 * @description Schedulable entry point for daily TripSphere 360 reminders and SLA escalations.
 */
public with sharing class TripSphereScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        Database.executeBatch(new UpcomingTripReminderBatch(), 50);
        Database.executeBatch(new OverdueCaseEscalationBatch(), 50);
    }

    public static String scheduleDaily(String jobName, String cronExp) {
        String name = String.isNotBlank(jobName) ? jobName : 'TripSphere 360 Daily Automation';
        String cron = String.isNotBlank(cronExp) ? cronExp : '0 0 8 * * ?';
        return System.schedule(name, cron, new TripSphereScheduler());
    }
}
