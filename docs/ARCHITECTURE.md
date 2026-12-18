# TripSphere 360 — System Architecture

## 1. Diagram Reference & Overview

- **High-Level Architecture Diagram:** [docs/architecture-diagram.md](architecture-diagram.md)
- **Entity Relationship Diagram (ERD):** [docs/data-model-erd.md](data-model-erd.md)

### Architecture Diagram Explanation
The architecture diagram in [docs/architecture-diagram.md](architecture-diagram.md) traces requests top-down from the four user roles (`Traveller`, `Travel Agent`, `Manager`, `Administrator`) governed by Permission Sets and Role Hierarchy (`TripSphere_VP_Operations` -> `TripSphere_Travel_Agent` -> `TripSphere_Traveller`) into the Lightning Experience UI (`TripSphere_360` app, `Trip_Record_Page`, and 18 LWCs). All UI components communicate via `@wire` or imperative `@AuraEnabled` calls to `with sharing` Apex service classes enforcing `USER_MODE` and `Security.stripInaccessible`. Beneath the service layer, business automation is split cleanly without duplication between declarative Record-Triggered Flows, the `TriggerHandler` Apex framework, Asynchronous Apex (`Queueable`, `Batchable`, `Schedulable`), `Travel_Alert_Event__e` Platform Events (`empApi`), and Named Credential callouts (`Open_Meteo_Weather_API`, `OSRM_Routing_API`) with safe fallbacks.

### Data Model ERD Explanation
The ERD in [docs/data-model-erd.md](data-model-erd.md) maps every implemented custom object, field, and relationship alongside standard Salesforce objects (`Account`, `Contact`, `Case`, `User`, `ContentDocument`, `ContentDocumentLink`) and `Travel_Alert_Event__e`. `Destination__c` (`ReadWrite`) anchors catalog data (`Travel_Package__c` via Master-Detail), while `Trip__c` (`Private` OWD) serves as the central operational hub owning Master-Detail hierarchies for `Trip_Member__c`, `Itinerary__c` -> `Activity__c`, `Booking__c`, and `Expense__c` -> `Expense_Share__c`. `Trip_Payment__c` (used instead of a pre-existing `Payment__c` in the org), `Emergency_Contact__c`, `Travel_Alert__c`, and `Case` connect via Lookups so security, sharing (`Trip__Share`), and cascade deletion stay tightly governed.

---

## 2. Layered Salesforce Architecture Summary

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

## 3. Automation Split (Flow vs. Apex)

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

## 4. External Integrations & Transparent Fallbacks

- **Weather Assistant (`WeatherIntegrationService`):** Uses Named Credential `Open_Meteo_Weather_API` (`https://api.open-meteo.com`). If coordinates or outbound access fail, returns clearly labelled **DEMO DATA** forecasts and weather advisories.
- **Journey Optimizer (`RouteIntegrationService`):** Uses Named Credential `OSRM_Routing_API` (`https://router.project-osrm.org`). Falls back seamlessly to saved destination/activity coordinates with Haversine distance calculation and Nearest-Neighbor route optimization.
- **Bookings & Payments:** Explicitly marked as `Is_Simulated__c = true` (manually managed / simulated ledger) when no live third-party provider is connected.
