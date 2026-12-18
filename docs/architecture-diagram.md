# TripSphere 360 — Salesforce Application Architecture Diagram

This diagram illustrates the end-to-end architecture implemented in `force-app/main/default/`, showing how the four user personas interact with the Lightning Web Component (LWC) UI layer, Apex service layer, Trigger Handler framework, Record-Triggered Flows, Asynchronous Apex, Platform Events, Named Credential integrations, and the Salesforce data and security layer.

```mermaid
flowchart TB
    subgraph Users["User Roles & Security Controls"]
        U1["Traveller (TripSphere_Traveller)"]
        U2["Travel Agent (TripSphere_Travel_Agent)"]
        U3["Manager (TripSphere_Manager)"]
        U4["Administrator (TripSphere_Admin)"]
        RH["Role Hierarchy: VP Operations -> Travel Agent -> Traveller"]
    end

    subgraph UI["Lightning Experience UI (TripSphere_360 App & Trip_Record_Page)"]
        LWC_Home["Home & Analytics: tripSphereDashboard, travelAnalytics"]
        LWC_Disc["Discovery: destinationExplorer, destinationCard, destinationRecommendation"]
        LWC_Plan["Planning: tripCreator, tripList, tripDetails, itineraryBuilder, itineraryTimeline"]
        LWC_Ops["Bookings & Group: bookingManager, groupTripManager, expenseTracker, expenseSplitter"]
        LWC_Care["Care & Integrations: journeyMap, weatherPanel, travelWallet, travelSOS, travelSupport"]
    end

    subgraph Apex["Apex Service Layer (with sharing, USER_MODE, stripInaccessible)"]
        SVC_Disc["DestinationService, DestinationRecommendationService"]
        SVC_Plan["TripService, ItineraryService, BookingService"]
        SVC_Grp["GroupTripService, ExpenseCalculationService"]
        SVC_Care["TravelSupportService, TravelAlertService, TripDashboardController"]
        SVC_Int["WeatherIntegrationService, RouteIntegrationService"]
    end

    subgraph Auto["Automation: Trigger Handlers, Flows & Async Apex"]
        TH["TriggerHandler Base -> TripTriggerHandler, ExpenseTriggerHandler, TripMemberTriggerHandler"]
        FLW["Record-Triggered Flows: Trip_Calculate_Duration_Flow, Trip_Over_Budget_Alert_Flow, Booking_Status_Notification_Flow, Case_Travel_Escalation_Due_Flow"]
        ASYNC["Async Apex: TripChangeNotificationQueueable, UpcomingTripReminderBatch, OverdueCaseEscalationBatch, TripSphereScheduler"]
        PE["Platform Event: Travel_Alert_Event__e & TravelNotificationService"]
    end

    subgraph Ext["External REST Integrations (Named Credentials)"]
        NC1["Open_Meteo_Weather_API (Fallback: Demo Weather Data)"]
        NC2["OSRM_Routing_API (Fallback: Saved Coordinates + Haversine)"]
    end

    subgraph Data["Salesforce Data, Files & Analytics Layer"]
        DB_Cat["Catalog: Destination__c, Travel_Package__c"]
        DB_Trip["Core Trip & Ops: Trip__c (Private OWD), Trip_Member__c, Itinerary__c, Activity__c, Booking__c"]
        DB_Fin["Expenses & Ledger: Expense__c, Expense_Share__c, Trip_Payment__c"]
        DB_Care["Care & CRM: Emergency_Contact__c, Travel_Alert__c, Case, Contact, Account, User"]
        DB_Files["Salesforce Files: ContentDocument, ContentDocumentLink"]
        DB_Share["Sharing: Trip__Share (Trip_Collaborator__c) & Share_Traveller_Trips_With_Agents"]
        DB_Rep["Analytics: 9 Reports (TripSphere_360_Reports) & TripSphere_360_Executive_Dashboard"]
    end

    Users -->|"Permission Sets & FLS"| UI
    RH --> DB_Share

    LWC_Home -->|"@wire / empApi"| SVC_Care
    LWC_Disc -->|"@wire / imperative"| SVC_Disc
    LWC_Plan -->|"@wire / imperative"| SVC_Plan
    LWC_Ops -->|"@wire / imperative"| SVC_Grp
    LWC_Ops -->|"@wire / imperative"| SVC_Plan
    LWC_Care -->|"@wire / imperative"| SVC_Care
    LWC_Care -->|"@wire / imperative"| SVC_Int

    SVC_Int -->|"HTTP GET"| NC1
    SVC_Int -->|"HTTP GET"| NC2

    Apex -->|"DML & SOQL/SOSL"| Data
    DB_Trip -->|"DML Triggers"| TH
    DB_Fin -->|"DML Triggers"| TH
    DB_Trip -->|"Before/After Save"| FLW
    DB_Care -->|"Case Before Save"| FLW

    TH -->|"Sync Actual_Expense__c"| SVC_Grp
    TH -->|"Sync Trip__Share"| DB_Share
    TH -->|"Enqueue"| ASYNC
    ASYNC -->|"Persist & Publish"| PE
    FLW -->|"Create Alerts"| DB_Care
    PE -->|"empApi Subscription"| LWC_Home
    Data --> DB_Rep
```
