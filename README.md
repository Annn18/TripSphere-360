# TripSphere 360 — Advanced Salesforce Travel Planning & Management Ecosystem

> **Plan Smarter. Travel Better. Experience More.**

TripSphere 360 is an end-to-end, enterprise-grade travel planning, itinerary building, booking, group collaboration, expense splitting, emergency SOS, travel wallet, and support CRM platform built natively on **Salesforce Lightning Experience**, **Apex**, **Lightning Web Components (LWC)**, **Record-Triggered Flows**, **Platform Events**, **Asynchronous Apex**, and **Salesforce Analytics**.

*(Note: All pre-existing CRM Sales & Lead Management components in this repository remain intact alongside TripSphere 360.)*

---

## Key Modules Implemented

| Module | Capabilities | Core Components |
| --- | --- | --- |
| **A. Destination Explorer** | Search by city/country/region via SOSL + SOQL, filter by budget, category, season, popularity; view packages & helplines | `DestinationService`, `destinationExplorer`, `destinationCard` |
| **B. Smart Destination Matchmaker** | Rule-based 0–100 suitability scoring engine (budget, duration, travellers, category, weather, interests) behind an AI-ready `RecommendationProvider` interface | `DestinationRecommendationService`, `destinationRecommendation` |
| **C. Trip Management** | Create, edit, filter (Upcoming/Completed), track statuses (`Planning`, `Confirmed`, `Ongoing`, `Completed`, `Cancelled`), auto-generate days & organizer membership | `TripService`, `tripCreator`, `tripList`, `tripDetails` |
| **D. Dynamic Itinerary Builder** | Day-wise timeline, activity scheduling, sequence reordering, daily cost roll-ups, destination alternative suggestions | `ItineraryService`, `itineraryBuilder`, `itineraryTimeline` |
| **E. Journey Optimizer** | Interactive `lightning-map` of planned stops, OSRM Named Credential distance/duration + Haversine/Nearest-Neighbor route optimization fallback | `RouteIntegrationService`, `journeyMap`, `OSRM_Routing_API` |
| **F. Booking Management** | Hotel, Flight, Train, Bus, Cab, Activities tracking with status audit history & explicit `Is_Simulated__c` manual/simulated transparency | `BookingService`, `bookingManager`, `Booking_Status_Notification_Flow` |
| **G. Group Travel Collaboration** | Invite/remove members, assign roles, Apex Managed Sharing (`Trip__Share`), destination & activity voting | `GroupTripService`, `TripMemberTriggerHandler`, `groupTripManager` |
| **H. Smart Expense Splitter** | Equal (penny-exact), Custom, and Personal splits, member net balances, greedy "who owes whom" settlement plan, simulated ledger settlements (`Trip_Payment__c`) | `ExpenseCalculationService`, `ExpenseTriggerHandler`, `expenseTracker`, `expenseSplitter` |
| **I. Weather-Aware Assistant** | 5-day forecast via `Open_Meteo_Weather_API` Named Credential + clearly labelled Demo Data fallback & weather-smart activity tips | `WeatherIntegrationService`, `weatherPanel` |
| **J. Travel SOS & Assistance** | Emergency contacts, destination helplines, urgent SOS `Case` & critical `Travel_Alert__c` creation (with clear non-replacement disclaimer) | `TravelSupportService`, `travelSOS` |
| **K. Digital Travel Wallet** | Upload, categorize, preview, and delete tickets, confirmations, vouchers, and receipts using Salesforce Files (`ContentDocument`) | `TravelSupportService`, `travelWallet` |
| **L. Travel Support CRM** | Standard `Case` tracking for disputes, cancellations, refunds, SLA `Escalation_Due_Date__c`, and automated overdue batch escalation | `TravelSupportService`, `Case_Travel_Escalation_Due_Flow`, `OverdueCaseEscalationBatch`, `travelSupport` |
| **Home & Analytics** | Live Salesforce KPIs, real-time `Travel_Alert_Event__e` (`empApi`) alerts, Manager analytics, 9 Reports & Executive Dashboard | `TripDashboardController`, `tripSphereDashboard`, `travelAnalytics`, Reports & Dashboard |

---

## Documentation

- **System Architecture & Flow vs. Apex Split:** [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- **Data Model & Security Model:** [docs/DATA_MODEL.md](docs/DATA_MODEL.md)
- **Development Progress Tracker:** [DEVELOPMENT_PROGRESS.md](DEVELOPMENT_PROGRESS.md)

---

## Project Structure

```text
force-app/main/default/
├── applications/       # TripSphere_360 Lightning App (+ CRM_Sales_Hub)
├── classes/            # Apex domain services, trigger handlers, batch/queueable/scheduler, tests
├── dashboards/         # TripSphere_360_Dashboards / TripSphere_360_Executive_Dashboard
├── flexipages/         # Trip_Record_Page
├── flows/              # 4 Record-Triggered Flows (Duration, Over-Budget, Booking Alert, Case SLA)
├── layouts/            # Page layouts for all 12 custom objects
├── lwc/                # 18 TripSphere 360 LWCs (+ CRM Sales LWCs)
├── namedCredentials/   # Open_Meteo_Weather_API, OSRM_Routing_API
├── objects/            # 12 custom objects, Travel_Alert_Event__e, Contact/Case/Lead extensions
├── permissionsets/     # TripSphere_Admin, TripSphere_Manager, TripSphere_Travel_Agent, TripSphere_Traveller
├── reports/            # TripSphere_360_Reports (9 operational & executive reports)
├── roles/              # TripSphere_VP_Operations -> TripSphere_Travel_Agent -> TripSphere_Traveller
├── sharingRules/       # Trip__c agent assistance sharing rule
├── tabs/               # Custom object tabs + LWC app tabs
└── triggers/           # TripTrigger, ExpenseTrigger, TripMemberTrigger
```

---

## Setup & Deployment Instructions

### 1. Authenticate & Deploy to Salesforce Org
```bash
sf org login web --alias my-org --set-default
sf project deploy start --source-dir force-app -o my-org
```

### 2. Assign Permission Sets
Assign the appropriate role permission set(s) to users:
```bash
sf org assign permset --name TripSphere_Admin -o my-org
# Additional role permission sets:
# TripSphere_Traveller | TripSphere_Travel_Agent | TripSphere_Manager
```

### 3. Seed Sample Destinations & Trips (Optional Demo Data)
```bash
sf apex run --file scripts/apex/seed_destinations.apex -o my-org
sf apex run --file scripts/apex/seed_sample_trip.apex -o my-org
```

### 4. Schedule Daily Reminders & Case Escalations (Optional)
Run via Anonymous Apex:
```apex
TripSphereScheduler.scheduleDaily('TripSphere 360 Daily Automation', '0 0 8 * * ?');
```

### 5. External API Integration Notes
- `Open_Meteo_Weather_API` (`https://api.open-meteo.com`) and `OSRM_Routing_API` (`https://router.project-osrm.org`) are pre-configured as Named Credentials with `NoAuthentication`.
- No API keys or secrets are stored in source control. If outbound callouts are blocked in a restricted org, `WeatherIntegrationService` returns clearly labelled **DEMO DATA** and `RouteIntegrationService` uses saved coordinates with Haversine optimization.

---

## Testing Instructions

Run all TripSphere 360 Apex tests with coverage:
```bash
sf apex run test \
  -n DestinationServicesTest \
  -n TripAndItineraryServiceTest \
  -n BookingAndDashboardTest \
  -n GroupAndExpenseServiceTest \
  -n IntegrationsSupportAndAsyncTest \
  --code-coverage --wait 10 -o my-org
```

Run LWC formatting/lint checks locally:
```bash
npm run prettier:verify
npm run lint
```

---

## Screenshots

*(Add screenshots of `TripSphere 360` Home Dashboard, Destination Explorer, Smart Matchmaker, Dynamic Itinerary Builder, Group Expense Splitter, Journey Optimizer Map, and Executive Dashboard after opening `sf org open`.)*
