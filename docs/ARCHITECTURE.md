# TripSphere 360 — System Architecture

## 1. Layered Salesforce Architecture

TripSphere 360 follows an enterprise separation of concerns across UI, Apex Domain Services, Trigger Handlers, Declarative Flows, Asynchronous Jobs, and Security Controls:

```text
Lightning Web Components (SLDS)
  ├── Home & Analytics: tripSphereDashboard, travelAnalytics
  ├── Discovery:        destinationExplorer, destinationCard, destinationRecommendation
  ├── Planning:         tripCreator, tripList, tripDetails, itineraryBuilder, itineraryTimeline
  ├── Operations:       bookingManager, groupTripManager, expenseTracker, expenseSplitter
  └── Travel Care:      journeyMap, weatherPanel, travelWallet, travelSOS, travelSupport
        │
        ▼ (@AuraEnabled / @wire / imperative + empApi)
Apex Service Layer (with sharing + USER_MODE / Security.stripInaccessible)
  ├── DestinationService, DestinationRecommendationService (RecommendationProvider interface)
  ├── TripService, ItineraryService, BookingService
  ├── GroupTripService, ExpenseCalculationService
  ├── WeatherIntegrationService, RouteIntegrationService (Named Credential callouts + fallbacks)
  └── TravelAlertService, TravelNotificationService, TravelSupportService, TripDashboardController
        │
        ├──► Trigger Handler Framework (TriggerHandler base)
        │      ├── TripTriggerHandler          -> Enqueues TripChangeNotificationQueueable
        │      ├── ExpenseTriggerHandler       -> Recalculates Trip__c.Actual_Expense__c
        │      └── TripMemberTriggerHandler    -> Synchronizes Apex Managed Sharing (Trip__Share)
        │
        ├──► Declarative Record-Triggered Flows (Zero duplication with Apex)
        │      ├── Trip_Calculate_Duration_Flow     (Before-Save)
        │      ├── Trip_Over_Budget_Alert_Flow      (After-Save)
        │      ├── Booking_Status_Notification_Flow (After-Save)
        │      └── Case_Travel_Escalation_Due_Flow  (Before-Save)
        │
        └──► Asynchronous & Event-Driven Processing
               ├── Travel_Alert_Event__e            (Platform Event -> LWC empApi)
               ├── TripChangeNotificationQueueable  (Queueable Apex)
               ├── UpcomingTripReminderBatch        (Batch Apex + Booking auto-completion)
               ├── OverdueCaseEscalationBatch       (Batch Apex SLA escalation)
               └── TripSphereScheduler              (Daily Scheduled Apex)
```

## 2. Automation Split (Flow vs. Apex)

| Automation | Mechanism | Rationale |
| --- | --- | --- |
| Trip Duration Calculation | `Trip_Calculate_Duration_Flow` (Before-Save) | Fast, zero-DML declarative field calculation |
| Over-Budget Alert | `Trip_Over_Budget_Alert_Flow` (After-Save) | Declarative `Travel_Alert__c` creation on threshold breach |
| Booking Status Notification | `Booking_Status_Notification_Flow` (After-Save) | Declarative confirmation/cancellation alert |
| Travel Case SLA Due Date | `Case_Travel_Escalation_Due_Flow` (Before-Save) | Sets 2h SOS / 24h standard SLA before save |
| Trip Expense Rollup | `ExpenseTriggerHandler` -> `ExpenseCalculationService` | Bulkified `AggregateResult` rollup + member balance sync |
| Group Trip Sharing | `TripMemberTriggerHandler` | Dynamic `Trip__Share` (`Trip_Collaborator__c` reason) |
| Group Detail Change Notification | `TripTriggerHandler` -> `TripChangeNotificationQueueable` | Async fan-out + `Travel_Alert_Event__e` publishing |
| Reminders & Overdue Escalations | `TripSphereScheduler` -> Batch Apex | Scheduled multi-record processing |

## 3. External Integrations & Transparent Fallbacks

- **Weather Assistant (`WeatherIntegrationService`):** Uses Named Credential `Open_Meteo_Weather_API` (`https://api.open-meteo.com`). If coordinates or outbound access fail, returns clearly labelled **DEMO DATA** forecasts and weather advisories.
- **Journey Optimizer (`RouteIntegrationService`):** Uses Named Credential `OSRM_Routing_API` (`https://router.project-osrm.org`). Falls back seamlessly to saved destination/activity coordinates with Haversine distance calculation and Nearest-Neighbor route optimization.
- **Bookings & Payments:** Explicitly marked as `Is_Simulated__c = true` (manually managed / simulated ledger) when no live third-party provider is connected.
