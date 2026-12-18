# TripSphere 360

> **Plan Smarter. Travel Better. Experience More.**

A full-stack, multi-role **Salesforce Travel Planning & Management Ecosystem** built natively on Salesforce Lightning Experience using Custom Objects, Apex Services, Trigger Handler Architecture, Lightning Web Components (LWC), Record-Triggered Flows, Asynchronous Apex, Platform Events, Named Credential Integrations, Sharing & Permission Controls, and Salesforce Reports & Dashboards.

---

## 1. Project Overview

**TripSphere 360** turns Salesforce into the central operational backend, relational data store, and Lightning UI for end-to-end travel planning and management. Travellers, Travel Agents, Managers, and Administrators collaborate inside a single Salesforce DX application (`TripSphere_360`) spanning destination discovery, rule-based destination matchmaking, day-by-day itinerary planning, route optimization, booking tracking, group collaboration with dynamic Apex sharing, automated expense splitting, weather-aware recommendations, emergency SOS handling, digital travel document storage, and support case management.

*(This repository preserves pre-existing `CRM_Sales_Hub` components alongside TripSphere 360 without modification.)*

---

## 2. Problem Statement

Travel planning and group trip management are typically fragmented across disconnected spreadsheets, chat threads, static itineraries, manual expense calculators, and separate file folders—leading to:

- No unified view of trip budgets vs. actual expenses or booking statuses.
- Manual, error-prone group cost splitting and unclear settlement balances ("who owes whom").
- Lack of structured privacy and role-based access between travellers, travel agents, and operations managers.
- Delayed visibility into budget overruns, overdue support tickets, or destination weather disruptions.

**TripSphere 360** solves these gaps on the Salesforce Platform by unifying data modeling, declarative and programmatic automation, real-time event notifications, and SLDS-aligned Lightning Web Components in a single governed org.

---

## 3. Key Features

### Destination Discovery & Matchmaking
- **Destination Explorer (`destinationExplorer`, `destinationCard`):** Browse active destinations, search by city/country/activities via SOSL + SOQL (`DestinationService`), filter by region, all 8 travel categories (`Mountains`, `Beaches`, `Adventure`, `Historical Places`, `Wildlife`, `Religious Tourism`, `Relaxation`, `Budget Travel`), best season, max budget, and popularity, and view curated `Travel_Package__c` options and emergency helplines.
- **Smart Destination Matchmaker (`destinationRecommendation`, `DestinationRecommendationService`):** Rule-based 0–100 suitability scoring algorithm evaluating category match (30 pts), group budget fit (30 pts), weather preference (15 pts), travel interests overlap (15 pts), and popularity/package availability (10 pts), structured behind a `RecommendationProvider` interface ready for future AI service integration without claiming live AI calls.

### Trip Planning, Itineraries & Route Optimization
- **Trip Management (`tripCreator`, `tripList`, `tripDetails`, `TripService`):** Create, edit, filter (`Upcoming` / `Completed` / `Status`), and cancel trips (`Planning`, `Confirmed`, `Ongoing`, `Completed`, `Cancelled`), with package auto-fill, automatic organizer `Trip_Member__c` creation, and one-click day generation.
- **Dynamic Itinerary Builder (`itineraryBuilder`, `itineraryTimeline`, `ItineraryService`):** Manage day-wise `Itinerary__c` containers and `Activity__c` records with start/end times, location coordinates, cost estimates, alternative activity flags, sequence reordering, and quick-add suggestions from destination highlights.
- **Journey Optimizer (`journeyMap`, `RouteIntegrationService`):** Renders planned activity stops on `lightning-map`, estimates driving distance and duration via the `OSRM_Routing_API` Named Credential, and falls back to saved coordinates with Haversine distance and Nearest-Neighbor stop reordering when external routing is unavailable.

### Bookings, Group Collaboration & Expense Splitting
- **Booking Management (`bookingManager`, `BookingService`):** Tracks `Hotel`, `Flight`, `Train`, `Bus`, `Cab`, and `Activities` reservations (`Pending`, `Confirmed`, `Cancelled`, `Completed`, `Failed`), auto-generates confirmation references, maintains a timestamped `Status_History__c` audit trail, and explicitly flags manually managed/simulated records (`Is_Simulated__c = true`).
- **Group Travel Collaboration (`groupTripManager`, `GroupTripService`):** Invite or remove trip members, assign group roles (`Organizer`, `Co-Organizer`, `Participant`, `Viewer`), vote on candidate destinations and itinerary activities, and enforce private record sharing via Apex Managed Sharing (`Trip__Share`).
- **Smart Expense Splitter (`expenseTracker`, `expenseSplitter`, `ExpenseCalculationService`):** Logs expenses across categories with `Equal` (penny-exact distribution), `Custom`, and `Personal` splits, computes member net balances, generates a minimum-transfer settlement plan, and records settlement ledger entries in `Trip_Payment__c` (without live bank/card processing).

### Travel Care, Analytics & Support CRM
- **Weather-Aware Travel Assistant (`weatherPanel`, `WeatherIntegrationService`):** Fetches 5-day destination forecasts via the `Open_Meteo_Weather_API` Named Credential, creates weather `Travel_Alert__c` advisories, suggests weather-smart activity adjustments, and falls back to clearly labelled **DEMO DATA** when outbound access or coordinates are unavailable.
- **Travel SOS & Emergency Assistance (`travelSOS`, `TravelSupportService`):** Stores trip `Emergency_Contact__c` details and insurance policy references, surfaces destination helplines, raises high-priority SOS `Case` records and critical `Travel_Alert__c` alerts, and displays an explicit disclaimer that it does not replace local emergency services.
- **Digital Travel Wallet (`travelWallet`):** Uploads, categorizes (`Booking Confirmation`, `Flight / Train Ticket`, `Hotel Voucher`, `Expense Receipt`, `Passport / Visa`, `Travel Insurance`), previews, and deletes trip files via native Salesforce Files (`ContentDocument` / `ContentDocumentLink`).
- **Travel Support CRM (`travelSupport`):** Manages travel disputes, cancellation requests, and refund inquiries using standard `Case` records with `Escalation_Due_Date__c` SLA tracking and automated overdue escalation.
- **Home Command Center & Executive Analytics (`tripSphereDashboard`, `travelAnalytics`, `TripDashboardController`):** Displays live KPIs, upcoming trips/bookings, budget utilization, real-time `Travel_Alert_Event__e` alerts via `empApi`, manager analytics breakdowns, 9 Salesforce Reports, and `TripSphere_360_Executive_Dashboard`.

---

## 4. Salesforce Technologies Used

- **Platform & UI:** Salesforce Developer Edition (API `62.0` metadata / `68.0` org), Lightning Experience, Lightning Web Components (18 TripSphere LWCs + SLDS styling, `lightning-map`, `lightning-file-upload`, `lightning/empApi`, `lightning/confirm`, `NavigationMixin`)
- **Backend & Async Apex:** Apex Domain Services (`with sharing`, `WITH USER_MODE`, `AccessLevel.USER_MODE`, `Security.stripInaccessible`), Trigger Handler Pattern (`TriggerHandler` base class + `TripTriggerHandler`, `ExpenseTriggerHandler`, `TripMemberTriggerHandler`), `Queueable` (`TripChangeNotificationQueueable`), `Database.Batchable` (`UpcomingTripReminderBatch`, `OverdueCaseEscalationBatch`), `Schedulable` (`TripSphereScheduler`), SOQL, SOSL
- **Declarative Automation & Events:** 4 active Record-Triggered Flows (`Trip_Calculate_Duration_Flow`, `Trip_Over_Budget_Alert_Flow`, `Booking_Status_Notification_Flow`, `Case_Travel_Escalation_Due_Flow`), Validation Rules, Roll-Up Summary Fields, Formula Fields, Platform Event (`Travel_Alert_Event__e`)
- **Integrations:** REST API Callouts via Named Credentials (`Open_Meteo_Weather_API`, `OSRM_Routing_API`) with `HttpCalloutMock` test coverage and explicit fallback modes
- **Security & Analytics:** Role Hierarchy (3 roles), OWD (`Private` on `Trip__c`), Sharing Rules, Apex Managed Sharing (`Trip__Share` with `Trip_Collaborator__c` sharing reason), 4 Permission Sets (`TripSphere_Traveller`, `TripSphere_Travel_Agent`, `TripSphere_Manager`, `TripSphere_Admin`), 9 Summary Reports, 1 Executive Dashboard
- **Tooling & Testing:** Salesforce DX (`sf` CLI), Apex Unit Tests (`TripSphereTestDataFactory` + 5 test classes)

---

## 5. Application Architecture

```text
Lightning Web Components (force-app/main/default/lwc/)
  ├── Command & Analytics: tripSphereDashboard, travelAnalytics
  ├── Discovery:           destinationExplorer, destinationCard, destinationRecommendation
  ├── Trips & Itinerary:   tripCreator, tripList, tripDetails, itineraryBuilder, itineraryTimeline
  ├── Bookings & Group:    bookingManager, groupTripManager, expenseTracker, expenseSplitter
  └── Travel Care & CRM:   journeyMap, weatherPanel, travelWallet, travelSOS, travelSupport
        │
        ▼ (@AuraEnabled / @wire / imperative + lightning/empApi)
Apex Service Layer (with sharing + USER_MODE / Security.stripInaccessible)
  ├── DestinationService, DestinationRecommendationService
  ├── TripService, ItineraryService, BookingService
  ├── GroupTripService, ExpenseCalculationService
  ├── WeatherIntegrationService, RouteIntegrationService
  └── TravelAlertService, TravelNotificationService, TravelSupportService, TripDashboardController
        │
        ├──► Trigger Handler Framework (TriggerHandler)
        │      ├── TripTrigger        -> TripTriggerHandler -> TripChangeNotificationQueueable
        │      ├── ExpenseTrigger     -> ExpenseTriggerHandler -> ExpenseCalculationService
        │      └── TripMemberTrigger  -> TripMemberTriggerHandler -> Trip__Share sync
        │
        ├──► Record-Triggered Flows
        │      ├── Trip_Calculate_Duration_Flow (Before-Save)
        │      ├── Trip_Over_Budget_Alert_Flow (After-Save)
        │      ├── Booking_Status_Notification_Flow (After-Save)
        │      └── Case_Travel_Escalation_Due_Flow (Before-Save)
        │
        └──► Async Apex & Real-Time Events
               ├── Travel_Alert_Event__e (Platform Event)
               ├── UpcomingTripReminderBatch (Batch Apex)
               ├── OverdueCaseEscalationBatch (Batch Apex)
               └── TripSphereScheduler (Schedulable)
```

Detailed architecture notes are documented in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

---

## 6. Salesforce Data Model & Object Relationships

TripSphere 360 uses **12 Custom Objects**, **1 Platform Event**, and **4 Standard Objects** (`Account`, `Contact`, `Case`, `User`) + `ContentDocument` (Salesforce Files).

| Custom Object | Sharing Model | Key Relationships |
| --- | --- | --- |
| `Destination__c` | `ReadWrite` | Parent to `Travel_Package__c` (M-D), `Trip__c`, `Travel_Alert__c`, `Trip_Member__c` |
| `Travel_Package__c` | `ControlledByParent` | Master-Detail to `Destination__c` |
| `Trip__c` | `Private` | Lookups to `Destination__c`, `Travel_Package__c`, `Contact` (`Primary_Traveller__c`), `Account`, `User` (`Travel_Agent__c`); Roll-Up Summaries (`Total_Logged_Expenses__c`, `Total_Confirmed_Bookings__c`); Formulas (`Budget_Remaining__c`, `Budget_Utilization_Pct__c`, `Is_Over_Budget__c`) |
| `Trip_Member__c` | `ControlledByParent` | Master-Detail to `Trip__c`; Lookups to `User`, `Contact`, `Destination__c` (`Preferred_Destination__c`) |
| `Itinerary__c` | `ControlledByParent` | Master-Detail to `Trip__c`; Roll-Up Summary (`Estimated_Day_Cost__c`) |
| `Activity__c` | `ControlledByParent` | Master-Detail to `Itinerary__c`; Lookup to `Trip__c` |
| `Booking__c` | `ControlledByParent` | Master-Detail to `Trip__c`; Lookup to `Contact` |
| `Expense__c` | `ControlledByParent` | Master-Detail to `Trip__c`; Lookups to `Trip_Member__c`, `User`, `Booking__c` |
| `Expense_Share__c` | `ControlledByParent` | Master-Detail to `Expense__c`; Lookup to `Trip_Member__c` (`Restrict` delete); Formula (`Net_Owed__c`) |
| `Trip_Payment__c` | `Private` | Lookups to `Trip__c`, `Booking__c`, `Expense_Share__c`, `Trip_Member__c` (Payer & Payee) |
| `Emergency_Contact__c` | `Private` | Lookups to `Trip__c`, `Contact` |
| `Travel_Alert__c` | `Private` | Lookups to `Trip__c`, `Destination__c` |

*Note: `Trip_Payment__c` is used for TripSphere 360 settlement records to keep a pre-existing `Payment__c` object in the target org untouched.*

Standard object extensions:
- **`Contact`**: `Preferred_Travel_Category__c`, `Home_City__c`, `Loyalty_Tier__c`, `Passport_Expiry_Date__c`
- **`Case`**: `Trip__c`, `Booking__c`, `Travel_Issue_Category__c`, `Escalation_Due_Date__c`, `Is_SOS_Urgent__c`

Full schema and sharing details are documented in [docs/DATA_MODEL.md](docs/DATA_MODEL.md).

---

## 7. Automation & Business Logic

| Automation | Implementation | Purpose |
| --- | --- | --- |
| Trip duration calculation | `Trip_Calculate_Duration_Flow` (Before-Save Flow) | Computes inclusive `Duration_Days__c` from `Start_Date__c` and `End_Date__c` |
| Over-budget alerts | `Trip_Over_Budget_Alert_Flow` (After-Save Flow) | Logs a `High` severity `Travel_Alert__c` when `Actual_Expense__c > Budget__c` |
| Booking status notifications | `Booking_Status_Notification_Flow` (After-Save Flow) | Creates `Travel_Alert__c` on Confirmed creation or `Status__c` transitions |
| Travel Case SLA assignment | `Case_Travel_Escalation_Due_Flow` (Before-Save Flow) | Sets `High` priority + 2-hour SLA for `Is_SOS_Urgent__c`, or 24-hour SLA otherwise |
| Trip expense totals & balances | `ExpenseTrigger` -> `ExpenseTriggerHandler` -> `ExpenseCalculationService` | Bulkified `AggregateResult` rollup onto `Trip__c.Actual_Expense__c` |
| Collaborator record sharing | `TripMemberTrigger` -> `TripMemberTriggerHandler` | Grants/revokes `Trip__Share` (`Edit`/`Read`) for active `Trip_Member__c` users |
| Group trip change notifications | `TripTrigger` -> `TripTriggerHandler` -> `TripChangeNotificationQueueable` | Asynchronously notifies group members & publishes `Travel_Alert_Event__e` |
| Upcoming reminders & auto-complete | `UpcomingTripReminderBatch` (Batch Apex) | Sends reminders for trips starting within 3 days and closes past Confirmed bookings |
| Overdue case escalation | `OverdueCaseEscalationBatch` (Batch Apex) | Escalates open travel cases past `Escalation_Due_Date__c` |
| Scheduled orchestration | `TripSphereScheduler` (`Schedulable`) | Daily schedule entrypoint (`0 0 8 * * ?`) running both batch jobs |
| Data integrity rules | 12 Validation Rules | Enforces valid date windows, positive amounts/shares/durations, and non-negative costs |

### Security & Access Controls
- **Role Hierarchy:** `TripSphere_VP_Operations` -> `TripSphere_Travel_Agent` -> `TripSphere_Traveller`
- **Sharing:** `Trip__c` OWD is `Private`; `Share_Traveller_Trips_With_Agents` shares Traveller-owned trips with Travel Agents, while `TripMemberTriggerHandler` manages collaborator access.
- **Permission Sets:** `TripSphere_Traveller`, `TripSphere_Travel_Agent`, `TripSphere_Manager`, `TripSphere_Admin`.

---

## 8. Screenshots

No screenshots are currently available in `docs/screenshots/` (`docs/screenshots/` has not been populated yet). Capture the following views from Lightning Experience (`sf org open -o my-org` -> App Launcher -> **TripSphere 360**) and save them under `docs/screenshots/` to complete the gallery:

| Expected Filename | Screen / Component | Suggested Caption | Status |
| --- | --- | --- | --- |
| `docs/screenshots/home-dashboard.png` | `TripSphere_Home` (`tripSphereDashboard`) | TripSphere 360 Home Command Center with KPIs, Upcoming Trips, Bookings, and Live Alerts | Needed |
| `docs/screenshots/destination-explorer.png` | `Destination_Explorer` (`destinationExplorer`, `destinationCard`) | Destination Explorer with search, category/season/budget filters, and package details | Needed |
| `docs/screenshots/smart-matchmaker.png` | `Smart_Matchmaker` (`destinationRecommendation`) | Rule-Based Smart Destination Matchmaker suitability scoring results | Needed |
| `docs/screenshots/my-trips.png` | `My_Trips` (`tripList`, `tripCreator`) | Trip directory showing Upcoming/Completed filters and budget progress bars | Needed |
| `docs/screenshots/itinerary-builder.png` | `Trip_Record_Page` (`tripDetails`, `itineraryBuilder`, `itineraryTimeline`) | Dynamic Day-Wise Itinerary Builder with activity reordering and suggested highlights | Needed |
| `docs/screenshots/journey-map.png` | `Trip_Record_Page` (`journeyMap`) | Journey Optimizer interactive `lightning-map` and suggested stop order | Needed |
| `docs/screenshots/booking-manager.png` | `Bookings_Hub` (`bookingManager`) | Booking Management ledger tracking simulated reservations and status audit history | Needed |
| `docs/screenshots/group-expense-splitter.png` | `Trip_Record_Page` (`groupTripManager`, `expenseTracker`, `expenseSplitter`) | Group Travel Collaboration, voting, and Smart Expense Splitter settlement plan | Needed |
| `docs/screenshots/weather-assistant.png` | `Trip_Record_Page` (`weatherPanel`) | Weather-Aware Travel Assistant 5-day forecast and activity recommendations | Needed |
| `docs/screenshots/travel-sos-wallet-support.png` | `Trip_Record_Page` & `Travel_Support_Hub` (`travelSOS`, `travelWallet`, `travelSupport`) | Travel SOS Contacts, Digital Travel Wallet (Salesforce Files), and Support CRM Cases | Needed |
| `docs/screenshots/executive-analytics.png` | `Travel_Analytics` & `TripSphere_360_Executive_Dashboard` | Manager Travel Analytics LWC and Salesforce Executive Dashboard | Needed |

---

## 9. Installation & Setup Instructions

### Prerequisites
- Salesforce CLI (`sf`) installed and authenticated to a Developer Edition or Scratch Org
- Git

### 1. Clone & Authenticate
```bash
git clone https://github.com/Annn18/TripSphere-360.git
cd TripSphere-360
sf org login web --alias my-org --set-default
```

### 2. Deploy Metadata
```bash
sf project deploy start --source-dir force-app -o my-org
```

### 3. Assign Permission Sets
Assign `TripSphere_Admin` to your admin user, and assign `TripSphere_Traveller`, `TripSphere_Travel_Agent`, or `TripSphere_Manager` to respective role users:
```bash
sf org assign permset --name TripSphere_Admin -o my-org
```

### 4. Seed Sample Data (Optional)
Run the included idempotent Anonymous Apex scripts to populate 8 destinations, 8 travel packages, sample trips, itineraries, activities, bookings, a ₹12,000 4-friend expense split, emergency contact, and support case:
```bash
sf apex run --file scripts/apex/seed_destinations.apex -o my-org
sf apex run --file scripts/apex/seed_sample_trip.apex -o my-org
```

### 5. Schedule Daily Batch Automation (Optional)
Execute in Anonymous Apex (`sf apex run`):
```apex
TripSphereScheduler.scheduleDaily('TripSphere 360 Daily Automation', '0 0 8 * * ?');
```

### 6. Run Apex Tests
```bash
sf apex run test \
  -n DestinationServicesTest \
  -n TripAndItineraryServiceTest \
  -n BookingAndDashboardTest \
  -n GroupAndExpenseServiceTest \
  -n IntegrationsSupportAndAsyncTest \
  --code-coverage --wait 10 -o my-org
```
*(In the latest `--code-coverage` test run on `my-org`, all 10/10 TripSphere 360 Apex test methods passed with 88% test run coverage.)*

### 7. Open the App
```bash
sf org open -o my-org
```
Select **TripSphere 360** from the Salesforce App Launcher.

---

## 10. Future Enhancements

- Connect an external LLM/AI recommendation provider to `DestinationRecommendationService.RecommendationProvider` for personalized natural-language trip curation.
- Integrate live GDS/hotel/airline APIs and a payment gateway via Named Credentials to replace simulated bookings (`Is_Simulated__c`) and ledger settlements (`Trip_Payment__c`).
- Add automated LWC Jest unit test suites (`sfdx-lwc-jest`) and CI/CD validation workflows via GitHub Actions.
- Enable Experience Cloud portal exposure for external travellers using Customer Community licenses.

---

## 11. Author

**Anushka Raj**  
Salesforce Developer & Administrator  
GitHub: [https://github.com/Annn18](https://github.com/Annn18)
